using MAO.Core;

/// <summary>Things, the bag and what lies about (DESIGN 3.9): nothing appears or is lost, warmth included, and a damaged save keeps its rows.</summary>
static class ItemChecks
{
    static ItemKind Kind(string id) => ItemKinds.TryGet(id, out var kind) ? kind : throw new ArgumentException(id);
    static ItemStack Lot(string kind, int count, long warmth) => new(Kind(kind), count, warmth);
    static bool Balanced(Belongings b) => b.Unexplained().Count == 0;

    public static bool Run()
    {
        var h = new Harness("ITEMS");
        Table(h);
        Stacks(h);
        BagRules(h);
        PickingUp(h);
        PuttingDown(h);
        Earth(h);
        Using(h);
        Spells(h);
        Saving(h);
        DamagedSaves(h);
        ManySteps(h);
        return h.Report();
    }

    static void Table(Harness h)
    {
        h.Check(ItemKinds.All.Select(k => k.Id).Distinct().Count() == ItemKinds.All.Count, "every kind has an id of its own");
        h.Check(ItemKinds.All.All(k => k.Grams > 0 && k.StackSize > 0 && k.HeatCapacity > 0 && k.Material != "" && k.NameKey == "item_" + k.Id), "every kind has weight, places, heat capacity, material and a name key");
        h.Check(StartingThings.All.All(t => ItemKinds.TryGet(t.Kind, out _) && t.Count > 0) && StartingThings.All.Select(t => t.Id).Distinct().Count() == StartingThings.All.Count, "what lies about at the start is of known kinds, each at its own spot");
        h.Check(StartingThings.All.All(t => !LabBodies.TryGet(t.Id, out _)), "no thing takes the id of a lab body");
        h.Check(!ItemKinds.TryGet(null, out _) && !ItemKinds.TryGet("Stone", out _), "an unknown kind is not found");
    }

    static void Stacks(Harness h)
    {
        var lot = Lot("stone", 7, 145);
        var (taken, left) = lot.Part(3);
        h.Check(taken.Count == 3 && left.Count == 4 && taken.Warmth + left.Warmth == 145, "parting a lot keeps the number and the warmth to the last degree");
        h.Check(taken.With(left).Equals(lot), "joined again it is the same lot");
        h.Check(lot.Part(7).Taken.Equals(lot) && lot.Part(7).Left.Count == 0, "all of it leaves nothing");
        h.Check(!Lot("stone", 1, 49).FeelsLike(Lot("stone", 1, 50)) && Lot("stone", 1, 20).FeelsLike(Lot("stone", 4, 100)), "lots feel alike by the bands a hand can tell apart");
        h.Check(!Lot("stone", 11, 220).IsSound && !Lot("stone", 1, 201).IsSound && !Lot("stone", 0, 0).IsSound && Lot("stone", 10, 200).IsSound, "a lot is sound within its place and the limits of temperature");
    }

    static void BagRules(Harness h)
    {
        var b = new Belongings(new MagicModel());
        var bag = b.Bag;
        h.Check(bag.Stacks.Count == 2 && bag.CountOf("spade") == 1 && bag.CountOf("lantern") == 1 && bag.Grams == 2700, "the starting bag holds the spade and the lantern, and weighs them");
        for (var i = 1; i <= 5; i++) b.PickUp($"wild_stone_{i}");
        var place = bag.PlaceOf("stone");
        h.Check(place == 2 && bag.Stacks[2].Count == 5 && bag.Stacks[2].Warmth == 100, "alike things lie in one place");
        h.Check(bag.Split(place, 2) && bag.Stacks[2].Count == 3 && bag.Stacks[3].Count == 2 && bag.CountOf("stone") == 5, "a place is split into two");
        h.Check(!bag.Split(place, 3) && !bag.Split(place, 0) && !bag.Split(-1, 1) && !bag.Split(9, 1), "all of a place, none of it or no place cannot be split off");
        h.Check(bag.Move(3, 2) && bag.Stacks.Count == 3 && bag.Stacks[2].Count == 5, "moved onto its own kind it joins");
        h.Check(bag.Move(0, 2) && bag.Stacks[0].Kind!.Id == "stone" && bag.Stacks[2].Kind!.Id == "spade" && !bag.Move(1, 1) && !bag.Move(0, 7), "moved onto another kind they change places");
        bag.Split(0, 1);
        bag.Sort(BagOrder.Kind);
        h.Check(bag.Stacks.Select(s => s.Kind!.Id).SequenceEqual(new[] { "stone", "spade", "lantern" }) && bag.Stacks[0].Count == 5, "sorting closes gaps and follows the table");
        b.PickUp("wild_herb_1");
        bag.Sort(BagOrder.Weight);
        h.Check(bag.Stacks[0].Kind!.Id == "stone" && bag.Stacks[^1].Kind!.Id == "herb" && Balanced(b), "sorting by weight puts the heaviest place first");
    }

    static void PickingUp(Harness h)
    {
        var model = new MagicModel();
        var b = new Belongings(model);
        h.Check(b.Things.Count == StartingThings.All.Count && model.TryGetTarget("wild_stone_1", out var s) && s is { Temperature: 20, Movable: true } && model.TryGetTarget("wild_herb_1", out s) && !s.Movable,
            "what lies about is a target; what is rooted cannot be pushed");
        h.Check(b.PickUp("wild_stone_1").Status == ItemStatus.Ok && !model.TryGetTarget("wild_stone_1", out _) && b.PickUp("wild_stone_1").Status == ItemStatus.NotThere && Balanced(b), "picked up it has left the world, once");
        for (var i = 3; i > 0; i--) h.Check(b.TryGetThing("wild_splinter_1", out var cluster) && cluster.Count == i && b.PickUp("wild_splinter_1").Taken.Count == 1, $"a splinter is taken one by one ({i} there)");
        h.Check(!b.TryGetThing("wild_splinter_1", out _) && b.Bag.CountOf("splinter") == 3 && b.PickUp("wild_splinter_1").Status == ItemStatus.NotThere, "then there are no more; nothing grows back");
        b.BringEarth(18);
        h.Check(b.Bag.Grams == 2700 + 900 + 360 + 27000 && b.MayPickUp("wild_stone_2") == ItemStatus.TooHeavy && b.PickUp("wild_stone_2").Status == ItemStatus.TooHeavy && b.TryGetThing("wild_stone_2", out _),
            "a bag that is too heavy keeps everything and takes nothing more");
        h.Check(b.Quick.SequenceEqual(new[] { "stone", "splinter" }), "the first usable things lie ready by themselves");
    }

    static void PuttingDown(Harness h)
    {
        var model = new MagicModel();
        var b = new Belongings(model);
        for (var i = 1; i <= 3; i++) b.PickUp($"wild_stone_{i}");
        var (status, ids) = b.PutDown(2, 2);
        h.Check(status == ItemStatus.Ok && ids.SequenceEqual(new[] { "loose_1", "loose_2" }) && b.Bag.CountOf("stone") == 1 && ids.All(id => model.TryGetTarget(id, out var t) && t.Movable) && Balanced(b), "two stones put down lie as two things");
        h.Check(b.PutDown(2, 2).Status == ItemStatus.NotThere && b.PutDown(9, 1).Status == ItemStatus.NotThere && b.PutDown(2, 0).Status == ItemStatus.NotThere, "more than there is, or from no place, is refused");
        b.PickUp("loose_1");
        h.Check(b.PutDown(b.Bag.PlaceOf("stone"), 1).Ids[0] == "loose_3", "an id is never given out twice");
        b.Hold("lantern");
        h.Check(b.Hand == "lantern" && b.PutDown(b.Bag.PlaceOf("lantern"), 1).Status == ItemStatus.Ok && b.Hand == "", "a tool that is put down is no longer in the hand");
        b.BringEarth(19);
        h.Check(b.PutDown(b.Bag.PlaceOf("earth"), 19) is { Status: ItemStatus.Ok, Ids.Count: 1 } heap && model.TryGetTarget(heap.Ids[0], out var t2) && t2.HeatCapacity == Tunables.HeatEnergy, "earth lies in one heap, which still feels a heat");
        while (b.Things.Count < Tunables.MaxThings) { b.BringEarth(1); b.PutDown(b.Bag.PlaceOf("earth"), 1); }
        h.Check(b.PutDown(0, 1).Status == ItemStatus.TooManyThings && b.Bag.CountOf("spade") == 1 && Balanced(b), "when too much lies about, it stays in the bag");
    }

    static void Earth(Harness h)
    {
        var b = new Belongings(new MagicModel());
        h.Check(!b.Fill(), "no earth, no filling");
        h.Check(b.Dig() == "" && b.Bag.CountOf("earth") == 1 && Balanced(b) && b.Fill() && b.CountEverywhere("earth") == 0 && Balanced(b), "dug earth goes into the bag and out of it again");
        b.BringEarth(18);
        h.Check(b.Dig() == "loose_1" && b.CountEverywhere("earth") == 19 && b.Bag.CountOf("earth") == 18 && Balanced(b), "what no longer fits lies beside as a heap");
        b.Fill(); b.Fill();
        h.Check(b.PickUp("loose_1").Status == ItemStatus.Ok && b.Bag.CountOf("earth") == 17, "and is picked up when there is room");
        b.PutDown(b.Bag.PlaceOf("earth"), 17);
        b.PickUp("wild_stone_1"); b.PickUp("wild_stone_2");
        b.BringEarth(10);
        var part = b.PickUp("loose_2");
        h.Check(part.Status == ItemStatus.Ok && part.Taken.Count == 7 && b.TryGetThing("loose_2", out var rest) && rest.Count == 10 && Balanced(b), "of a heap that is too heavy a part is taken");
    }

    static void Using(Harness h)
    {
        var model = new MagicModel();
        var b = new Belongings(model);
        h.Check(b.Hold("spade") && b.Hand == "spade" && !b.Hold("stone") && !b.Hold("nothing") && b.Hand == "spade" && b.Hold("") && b.Hand == "", "only a tool that is there comes into the hand");
        h.Check(b.Draw() == ItemStatus.NotThere, "no splinter, no mana");
        b.PickUp("wild_splinter_1"); b.PickUp("wild_splinter_1");
        h.Check(b.Draw() == ItemStatus.StoreFull && b.Bag.CountOf("splinter") == 2 && model.Mana == 100, "a store without room for all of it leaves the splinter as it is");
        model.TrySpend(Tunables.SplinterMana);
        h.Check(b.Draw() == ItemStatus.Ok && model.Mana == 100 && b.Bag.CountOf("splinter") == 1 && b.Bag.CountOf("spent_splinter") == 1 && Balanced(b), "its mana goes into the store and an empty splinter is left (D48)");
        model.TrySpend(Tunables.SplinterMana + 1);
        model.Absorb("open", 0, Posture.Moving);
        model.TrySpend(0);
        h.Check(b.Draw() == ItemStatus.Ok && model.Mana == 99, "a part of the next mana does not get lost on the way");
        var full = new MagicModel();
        var c = new Belongings(full);
        c.PickUp("wild_splinter_1");
        full.TrySpend(Tunables.SplinterMana);
        full.Absorb("open", 0, Posture.Moving);
        h.Check(c.Draw() == ItemStatus.StoreFull && new MagicModel().TryRestore(full.Snapshot()), "a store that would be exactly full with a part left over takes nothing");
        h.Check(b.SetQuick(0, "stone") && b.SetQuick(1, "stone") && b.Quick.SequenceEqual(new[] { "", "stone" }) && !b.SetQuick(0, "herb") && !b.SetQuick(2, "stone") && b.SetQuick(1, ""), "a kind with a use lies ready in one place");
        h.Check(b.Learn("stone") && !b.Learn("stone") && !b.Learn("feather") && b.Known.Count == 1, "a kind is learned once");
    }

    static void Spells(Harness h)
    {
        var model = new MagicModel();
        var b = new Belongings(model);
        var both = new[] { SpellAction.Heat, SpellAction.Push };
        h.Check(model.Cast(both, "wild_stone_1", true).All(r => r.Status == CastStatus.Applied) && model.TryGetTarget("wild_stone_1", out var s) && s.Temperature == 30, "a spell acts on a thing that lies about");
        h.Check(model.Cast(both, "wild_clay_1", true) is var rows && rows[0].Status == CastStatus.Applied && rows[1].Status == CastStatus.InvalidMovementOrReaction, "what is rooted gets warm and does not move");
        h.Check(b.PickUp("wild_stone_1").Taken.Temperature == 30 && model.Cast(both, "wild_stone_1", true)[0].Status == CastStatus.NoTarget, "it is as warm in the bag as it was outside, and out of a spell's way there");
        var ids = b.PutDown(b.Bag.PlaceOf("stone"), 1).Ids;
        h.Check(model.TryGetTarget(ids[0], out s) && s.Temperature == 30, "put down again it is still warm");
        h.Check(model.Snapshot() is { Version: 1 } plain && plain.Bodies.Count == 0 && new MagicModel().TryRestore(plain), "the model's own snapshot does not mention things");
        b.BringEarth(3);
        var heap = b.PutDown(b.Bag.PlaceOf("earth"), 3).Ids[0];
        model.Cast(new[] { SpellAction.Heat }, heap, true);
        var part = b.PickUp(heap).Taken;
        b.Bag.Split(b.Bag.PlaceOf("earth"), 1);
        h.Check(part.Warmth == 3 * 21 && b.Bag.Stacks.Where(x => x.Kind!.Id == "earth").Sum(x => x.Warmth) == 63, "the warmth of a heap goes along with it");
    }

    static Belongings Lived(out MagicModel model)
    {
        model = new MagicModel();
        var b = new Belongings(model);
        foreach (var id in new[] { "wild_stone_1", "wild_stone_2", "wild_stone_3", "wild_splinter_1", "wild_herb_2" }) b.PickUp(id);
        model.Cast(new[] { SpellAction.Heat }, "wild_slate_1", true);
        model.TrySpend(20);
        b.Draw();
        b.Dig(); b.Dig(); b.Fill();
        b.PutDown(b.Bag.PlaceOf("stone"), 1);
        b.Learn("stone");
        b.Hold("spade");
        return b;
    }

    static bool Same(Belongings a, Belongings b)
    {
        var (x, y) = (a.Snapshot(), b.Snapshot());
        return x.Bag.SequenceEqual(y.Bag) && x.Things.Select(Text).OrderBy(t => t, StringComparer.Ordinal).SequenceEqual(y.Things.Select(Text).OrderBy(t => t, StringComparer.Ordinal))
            && x.Account.OrderBy(p => p.Key).SequenceEqual(y.Account.OrderBy(p => p.Key)) && x.Known.SequenceEqual(y.Known) && x.Quick.SequenceEqual(y.Quick) && x.Hand == y.Hand && x.NextThing == y.NextThing;
        static string Text(ThingRow t) => $"{t.Id} {t.Kind} {t.Count} {t.Warmth} {t.Rooted}";
    }

    static void Saving(Harness h)
    {
        var a = Lived(out var model);
        var loaded = new MagicModel();
        h.Check(loaded.TryRestore(model.Snapshot()), "the model restores beside the things");
        var b = new Belongings(loaded);
        h.Check(b.TryRestore(a.Snapshot()) && Same(a, b) && Balanced(b), "bag, things, accounts, knowledge, quick places and hand come back as they were");
        h.Check(loaded.TryGetTarget("wild_slate_1", out var slate) && slate.Temperature == 30 && !loaded.TryGetTarget("wild_stone_1", out _) && loaded.TryGetTarget("loose_1", out _), "the things of the save are the targets of the model, with their warmth");
        h.Check(b.PutDown(0, 1).Ids[0] == "loose_2", "the counter goes on after a load");
        var old = new Belongings(new MagicModel());
        old.BringEarth(40);
        h.Check(old.Bag.CountOf("spade") == 1 && old.Bag.CountOf("earth") == 40 && old.Bag.Stacks.Where(s => s.Kind!.Id == "earth").All(s => s.IsSound) && Balanced(old), "an old save opens with the starting bag and all its earth, however heavy");
    }

    static void DamagedSaves(Harness h)
    {
        var good = Lived(out _).Snapshot();
        BelongingsSnapshot With(IReadOnlyList<ItemStack>? bag = null, IReadOnlyList<ThingRow>? things = null, IReadOnlyDictionary<string, long>? account = null, string hand = "", int next = 0) =>
            new(bag ?? good.Bag, things ?? good.Things, account ?? good.Account, good.Known, good.Quick, hand, next == 0 ? good.NextThing : next);

        var feather = BelongingsSnapshot.ReadStack("feather", 3, 60, "{feather}");
        var crowd = BelongingsSnapshot.ReadStack("stone", 400, 8000, "{crowd}");
        h.Check(!feather.IsKnown && feather.Raw == "{feather}" && !crowd.IsKnown && BelongingsSnapshot.ReadStack("stone", 4, 80, "x") is { IsKnown: true, Raw: "" }, "a row of an unknown kind or an impossible number is kept as an unknown thing");
        var b = new Belongings(new MagicModel());
        h.Check(b.TryRestore(With(bag: good.Bag.Append(feather).ToArray())) && b.Bag.Stacks[^1].Raw == "{feather}" && Balanced(b), "it lies in the bag");
        b.Bag.Sort(BagOrder.Weight);
        h.Check(b.Bag.Stacks[^1].Raw == "{feather}" && b.PutDown(b.Bag.Stacks.Count - 1, 1).Status == ItemStatus.NotThere && !b.Bag.Split(b.Bag.Stacks.Count - 1, 1) && b.Snapshot().Bag[^1].Raw == "{feather}", "stays there through sorting and dropping, and is saved word for word");
        h.Check(b.TryRestore(With(things: good.Things.Append(new ThingRow("loose_1" , "feather", 1, 20, false, "{f}")).Where(t => t.Kind != "stone" || t.Id != "loose_1").ToArray())) && b.Bag.Stacks.Any(s => s.Raw == "{f}"), "an unknown thing of the world goes into the bag as unknown");
        h.Check(b.Unexplained().TryGetValue("stone", out var lost) && lost == -1, "and the account says what is missing");
        h.Check(b.TryRestore(With(bag: good.Bag.Append(Lot("herb", 2, 40)).ToArray())) && b.Unexplained()["herb"] == 2 && b.Bag.CountOf("herb") == 3, "too many are kept too, and told");
        var before = b.Snapshot();
        h.Check(!b.TryRestore(With(things: good.Things.Append(good.Things[0]).ToArray())) && !b.TryRestore(With(next: 1)) && !b.TryRestore(With(next: -1))
            && !b.TryRestore(With(things: new[] { new ThingRow("amber", "stone", 1, 20, false) })) && !b.TryRestore(With(things: new[] { new ThingRow("loose_01", "stone", 1, 20, false) }))
            && !b.TryRestore(With(account: new Dictionary<string, long> { ["stone"] = long.MaxValue })), "double ids, a counter behind its things, foreign ids and impossible accounts are refused");
        h.Check(b.Snapshot().Bag.SequenceEqual(before.Bag) && b.Things.Count == before.Things.Count, "and a refusal changes nothing");
        h.Check(b.TryRestore(With(hand: "stone")) && b.Hand == "" && b.TryRestore(With(hand: "lantern")) && b.Hand == "lantern", "a hand that cannot hold it is empty");
    }

    /// <summary>A long, seeded play: whatever the order, the accounts hold, the warmth of what is only moved stays, and the same steps end the same.</summary>
    static void ManySteps(Harness h)
    {
        var ok = true;
        Belongings Play(int seed)
        {
            var random = new Random(seed);
            var model = new MagicModel();
            var b = new Belongings(model);
            for (var i = 0; i < 400; i++)
            {
                var ids = b.Things.Select(t => t.Id).ToArray();
                var place = random.Next(-1, b.Bag.Stacks.Count + 1);
                switch (random.Next(9))
                {
                    case 0: case 1: case 2: if (ids.Length > 0) b.PickUp(ids[random.Next(ids.Length)]); break;
                    case 3: case 4: b.PutDown(place, random.Next(0, 4)); break;
                    case 5: b.Bag.Split(place, random.Next(0, 4)); break;
                    case 6: b.Bag.Move(place, random.Next(0, 6)); break;
                    case 7: if (random.Next(2) == 0) b.Fill(); else if (b.CanDig) b.Dig(); break;
                    default: if (ids.Length > 0) model.Cast(new[] { SpellAction.Heat }, ids[random.Next(ids.Length)], true); break;
                }
                ok &= Balanced(b) && b.Bag.Stacks.All(s => s.IsSound) && b.Bag.Grams <= b.Bag.Limit;
            }
            return b;
        }
        for (var seed = 1; seed <= 20; seed++)
        {
            var end = Play(seed);
            ok &= Same(end, Play(seed));
            var again = new Belongings(new MagicModel());
            ok &= again.TryRestore(end.Snapshot()) && Same(end, again);
        }
        h.Check(ok, "20 seeded plays of 400 steps keep every account, never overload the bag, repeat exactly and survive a save");
    }
}
