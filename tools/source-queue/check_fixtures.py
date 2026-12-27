"""Independent arithmetic oracle for the versioned example traces, not a gameplay implementation."""
import json
from pathlib import Path
import copy

MAX = 2**63 - 1

def need(condition, context):
    if not condition:
        raise ValueError(context)

def check(data):
    need(data["format"] == "mao.source-queue-scenarios/1", "format")
    cases = windows = 0
    names = set()
    for case in data["cases"]:
        name = case["name"]
        need(name not in names, "duplicate case")
        names.add(name)
        state = case["initial"]
        balance, rate, cursor, last, alive = (state[k] for k in ("balance","rate","cursor","lastWindow","alive"))
        ids = list(state["connections"])
        need(0 <= balance <= MAX and 0 <= rate <= MAX and -1 <= last <= MAX, name + ": initial amounts")
        need(len(ids) == len(set(ids)) and all(ids) and 0 <= cursor < max(1,len(ids)), name + ": initial order")
        need(alive or balance == 0, name + ": dead initial balance")
        for w in case["windows"]:
            context = f"{name}, window {w['id']}"
            need(alive and last < w["id"] <= MAX and w["id"] >= 0, context + ": time")
            for i in w.get("append", []):
                need(i and i not in ids, context + ": append")
                ids.append(i)
            requests = dict(w["requests"])
            need(len(requests) == len(w["requests"]) and set(requests) <= set(ids)
                 and all(0 < n <= MAX for n in requests.values()), context + ": requests")
            order = ids[cursor:] + ids[:cursor]
            need(order == w["order"], context + ": traversal order")
            allocated = {}
            statuses = []
            for i in order:
                amount = requests.get(i)
                reserved = sum(allocated.values())
                if amount is None: status = "NoRequest"
                elif amount > rate: status = "ExceedsRate"
                elif reserved + amount > rate: status = "InsufficientRate"
                elif reserved + amount > balance: status = "InsufficientEnergy"
                else:
                    status = "Allocated"
                    allocated[i] = amount
                statuses.append(status)
            reserved = sum(allocated.values())
            need(statuses == w["results"] and reserved == w["reserved"], context + ": reservation")
            accept = w["accept"]
            need(len(accept) == len(set(accept)) and set(accept) <= set(allocated), context + ": accepted subset")
            spent = sum(allocated[i] for i in accept)
            fate = w["fate"]
            need(fate in ("Survives","LostBeforeApply","LostInCommittedBatch"), context + ": fate")
            need(fate != "LostBeforeApply" or spent == 0, context + ": lost source debit")
            alive = fate == "Survives"
            remainder = 0 if alive else balance-spent
            ending = balance-spent-remainder
            if allocated:
                cursor = (ids.index(next(reversed(allocated)))+1) % len(ids)
            need((spent,remainder,ending,cursor) == (w["spent"],w["remainderToWorld"],w["balance"],w["cursor"]),
                 context + ": commit trace")
            need(0 <= ending <= balance and spent <= min(rate,balance), context + ": conservation")
            balance, last = ending, w["id"]
            windows += 1
        cases += 1
    return cases, windows

if __name__ == "__main__":
    data = json.loads((Path(__file__).resolve().parents[2] / "contracts/source-queue/source-queue.json").read_text())
    cases, windows = check(data)
    # Prove that the checker rejects deliberately altered expected results and malformed requests.
    mutations = [
        lambda d: d["cases"][0]["windows"][0].update(balance=19),
        lambda d: d["cases"][0]["windows"][0].update(cursor=0),
        lambda d: d["cases"][0]["windows"][0]["requests"].append(["B",6]),
        lambda d: d["cases"][0]["windows"][0].update(spent=0),
        lambda d: d["cases"][3]["windows"][0].update(accept=["A"]),
        lambda d: d["cases"][0]["windows"][1].update(id=1),
    ]
    for mutate in mutations:
        changed = copy.deepcopy(data)
        mutate(changed)
        try:
            check(changed)
        except ValueError:
            continue
        raise RuntimeError("Mutation escaped oracle")
    print(f"PASS {cases} scenarios, {windows} windows; {len(mutations)} invalid fixture mutations rejected (Python oracle only)")
