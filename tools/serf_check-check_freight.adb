separate (Serf_Check)
procedure Check_Freight is
   package CP renames Castle.Props;
   package CF renames Castle.Figures;
   use type CP.Crock_State;
   use type CP.Freight_Kind;
   use type CP.Cart_Freight;
   Origin : constant Vec3 := (1140.0, 1041.0, 16.25);
   Counts, Clearance, Ties, Supported : Boolean := True;
   Scenes, Pieces : Natural := 0;
   type Kinds is array (CP.Freight_Kind) of CF.Look_Id;
   Looks : constant Kinds :=
     [CP.Stone, CP.Log, CP.Hide, CP.Sheaf, CP.Basket_Of (CP.Berry_Heap), CP.Basket_Of (CP.Vegetable_Heap),
      CP.Basket_Of (CP.Apple_Heap), CP.Basket_Of (CP.Grain_Heap), CP.Sack (CP.Garden_Load),
      CP.Sack (CP.Sowing_Load), CP.Sack (CP.Bread_Load), CP.Sack];

   procedure Inspect (Angle : Float; Cargo : CP.Cart_Freight; Kit, Tied : Boolean;
                      Meal : CP.Crock_State := CP.No_Crock; Salt : Natural := 0; Last_Tie : Float := 1.0) is
      Fw : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
      Rt : constant Vec3 := (-Fw.Y, Fw.X, 0.0);
      Expected : CP.Cart_Freight := Cargo;
      Drawn : CP.Cart_Freight := CP.Empty_Bed;
      Peak : Float := 0.0;
      Ropes, Pots : Natural := 0;
      Last : array (CP.Freight_Kind) of Integer := [others => -1];
   begin
      CF.Begin_Frame;
      CP.Put_Cart (Origin, Angle, Salt, Hitched => True, Kit => Kit, Freight => Cargo, Meal => Meal, Tied => Tied,
                   Last_Tie => Last_Tie, Salt_In_Front => Salt > 0);
      Expected (CP.Bagged) := Expected (CP.Bagged) + Salt + Boolean'Pos (Meal /= CP.No_Crock);
      Scenes := Scenes + 1;
      for J in 0 .. CF.Box_Count - 1 loop
         declare
            B : CF.GPU_Box renames CF.Boxes (J);
            A : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
            O : constant Vec3 := (Float (A.Ox), Float (A.Oy), Float (A.Oz));
            X : constant Vec3 := (Float (A.Xx), Float (A.Xy), Float (A.Xz));
            Y : constant Vec3 := (Float (A.Yx), Float (A.Yy), Float (A.Yz));
            Z : constant Vec3 := (Float (A.Zx), Float (A.Zy), Float (A.Zz));
            Model : constant Positive := Natural (B.Layer) + 1;
         begin
            if Model = CP.Lead_Rope then
               Ropes := Ropes + 1;
            elsif Model = CP.Crock then
               Pots := Pots + 1;
            end if;
            for Kind in CP.Freight_Kind loop
               if Model = Looks (Kind) then
                  if Integer (B.Bone_Index) /= Last (Kind) then
                     Drawn (Kind) := Drawn (Kind) + 1;
                     Last (Kind) := Integer (B.Bone_Index);
                     if Kind = CP.Bundled_Straw then
                        declare
                           Fraction : constant Float := (if Drawn (Kind) = Cargo (Kind) then Last_Tie else 1.0);
                        begin
                           Supported := Supported and then abs (Z.Z ** 2 - Fraction) < 0.0001
                             and then abs (Dot (Y, Y) - 0.81 * Fraction) < 0.0001;
                        end;
                     elsif Kind = CP.Bagged and then Last_Tie < 1.0 then
                        --  Four columns. The first sack goes on top of
                        --  the shortest one, the partially filled tie.
                        declare
                           Seat : constant CP.Bed_Place :=
                             CP.On_Bed (Origin, Angle, Cargo, Kind, Kit, False, Rt, Last_Tie);
                           Floor : constant Float := Origin.Z + CP.Cart_Bed_M + 2.0 * CP.Sheaf_Half_M * Sqrt (Last_Tie);
                        begin
                           Supported := Supported and then abs (O.Z - Floor) < 0.0001
                             and then abs (Seat.Rest.O.Z - Floor) < 0.0001;
                        end;
                     end if;
                  end if;
                  for Corner in 0 .. 7 loop
                     declare
                        D : constant Vec3 := O - Origin
                          + (X * (Float (B.Lx) + Float (B.Sx) * Float (Corner mod 2))
                             + Y * (Float (B.Ly) + Float (B.Sy) * Float (Corner / 2 mod 2))
                             + Z * (Float (B.Lz) + Float (B.Sz) * Float (Corner / 4))) * Px;
                        Along : constant Float := Dot (D, Fw);
                        Across : constant Float := Dot (D, Rt);
                        Pad : constant Boolean := Kind = CP.Bagged and then Z.Z < 0.50;
                     begin
                        Clearance := Clearance and then abs Along < 1.005 and then abs Across < 0.51
                          and then D.Z >= CP.Cart_Bed_M - 0.0005
                          and then (not Kit or else Along < 0.325)
                          and then (Meal = CP.No_Crock or else Pad or else abs (Along + 0.48) > 0.22 or else abs Across > 0.19);
                        if not Pad then
                           Peak := Float'Max (Peak, D.Z);
                        end if;
                     end;
                  end loop;
               end if;
            end loop;
         end;
      end loop;
      for Count of Drawn loop
         Pieces := Pieces + Count;
      end loop;
      Counts := Counts and then Drawn = Expected and then (Pots > 0) = (Meal = CP.On_Pad);
      Ties := Ties and then (if Tied and then Peak > 1.05 then Ropes >= 6 and then Ropes mod 2 = 0 else Ropes = 0);
   end Inspect;

   --  The unassembled tool rack and its spares. Measure the boxes drawn,
   --  turned back to the cart's axes, for each carrier's load and for the
   --  kit cart from its arrival to a bare bed.
   procedure Inspect_Rack is
      use Castle.Caravan;
      type Span is record
         Lo : Vec3 := (others => 100.0);
         Hi : Vec3 := (others => -100.0);
      end record;
      Hand_M : constant := 0.19;   --  each palm from the middle of a load
      Room : constant array (Rack_Load) of Vec3 :=
        [Pail_1 .. Pail_4          => (0.22, 0.21, 0.29),
         Outer_Posts | Inner_Posts => (1.25, 0.21, 0.15),
         Shelf_Kit .. Lower_Sill   => (1.25, 0.45, 0.05),
         Roll_1 | Roll_2           => (0.38, 0.40, 0.20),
         Pick_Bundle               => (0.68, 0.31, 0.14),
         Spade_Bundle              => (1.06, 0.40, 0.17),
         Edge_Bundle               => (0.58, 0.41, 0.10),
         Axe_Bundle                => (0.71, 0.40, 0.15),
         Bow_Bundle                => (1.05, 0.41, 0.33),
         Spoon_Bundle              => (0.87, 0.10, 0.10)];
      Own : array (Rack_Load) of Natural := [others => 0];     --  boxes in the load
      Size : array (Rack_Load) of Vec3;
      Gap : array (Rack_Load) of Float := [others => 0.0];     --  palm to the nearest piece
      Seated : array (Rack_Load) of Boolean := [others => True];
      Bedded, Apart, Lifts : Boolean := True;
      Shut, Open : Natural := 0;                               --  boxes in the chest

      function Axis (X, Y, Z : CF.F32) return Vec3 is (Float (X), Float (Y), Float (Z));
      function Cover (A, B : Span) return Span is
        (Lo => (Float'Min (A.Lo.X, B.Lo.X), Float'Min (A.Lo.Y, B.Lo.Y), Float'Min (A.Lo.Z, B.Lo.Z)),
         Hi => (Float'Max (A.Hi.X, B.Hi.X), Float'Max (A.Hi.Y, B.Hi.Y), Float'Max (A.Hi.Z, B.Hi.Z)));

      function Extent (J : Natural; Angle : Float) return Span is
         B : CF.GPU_Box renames CF.Boxes (J);
         F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
         S : Span;
      begin
         for K in 0 .. 7 loop
            declare
               D : constant Vec3 := Axis (F.Ox, F.Oy, F.Oz) - Origin
                 + (Axis (F.Xx, F.Xy, F.Xz) * (Float (B.Lx) + Float (B.Sx) * Float (K mod 2))
                    + Axis (F.Yx, F.Yy, F.Yz) * (Float (B.Ly) + Float (B.Sy) * Float (K / 2 mod 2))
                    + Axis (F.Zx, F.Zy, F.Zz) * (Float (B.Lz) + Float (B.Sz) * Float (K / 4))) * Px;
               P : constant Vec3 :=
                 (D.X * Cos (Angle) + D.Y * Sin (Angle), D.Y * Cos (Angle) - D.X * Sin (Angle), D.Z);
            begin
               S := Cover (S, (Lo => P, Hi => P));
            end;
         end loop;
         return S;
      end Extent;

      --  Everything in the frame from box First on, or one look alone.
      function Drawn (Angle : Float; First : Natural := 0; Look : Natural := 0) return Span is
         S : Span;
      begin
         for J in First .. CF.Box_Count - 1 loop
            if Look = 0 or else Natural (CF.Boxes (J).Layer) + 1 = Look then
               S := Cover (S, Extent (J, Angle));
            end if;
         end loop;
         return S;
      end Drawn;

      function Reach (Palm : Vec3) return Float is
         Best : Float := 100.0;
      begin
         for J in 0 .. CF.Box_Count - 1 loop
            declare
               B : CF.GPU_Box renames CF.Boxes (J);
               F : CF.GPU_Bone renames CF.Bones (Natural (B.Bone_Index));
               D : constant Vec3 := Palm - Axis (F.Ox, F.Oy, F.Oz);
               --  Metres outside the box along one of its own axes.
               function Beyond (Along : Vec3; Low, Long : CF.F32) return Float is
                  Scale : constant Float := Sqrt (Dot (Along, Along));
                  P : constant Float := Dot (D, Along) / Scale;
                  From : constant Float := Float (Low) * Scale * Px;
               begin
                  return Float'Max (0.0, Float'Max (From - P, P - From - Float (Long) * Scale * Px));
               end Beyond;
            begin
               Best := Float'Min (Best, Sqrt (Beyond (Axis (F.Xx, F.Xy, F.Xz), B.Lx, B.Sx) ** 2
                                              + Beyond (Axis (F.Yx, F.Yy, F.Yz), B.Ly, B.Sy) ** 2
                                              + Beyond (Axis (F.Zx, F.Zy, F.Zz), B.Lz, B.Sz) ** 2));
            end;
         end loop;
         return Best;
      end Reach;

      --  Packed pieces may touch. Allow a millimetre for rounding.
      function Meet (A, B : Span) return Boolean is
        (Float'Min (A.Hi.X, B.Hi.X) - Float'Max (A.Lo.X, B.Lo.X) > 0.001
         and then Float'Min (A.Hi.Y, B.Hi.Y) - Float'Max (A.Lo.Y, B.Lo.Y) > 0.001
         and then Float'Min (A.Hi.Z, B.Hi.Z) - Float'Max (A.Lo.Z, B.Lo.Z) > 0.001);
      function Rests (Top, Below : Span) return Boolean is
        (abs (Top.Lo.Z - Below.Hi.Z) < 0.001
         and then Meet (Top, (Lo => Below.Lo, Hi => (Below.Hi.X, Below.Hi.Y, Top.Hi.Z))));
      function Inside (S : Span) return Boolean is
        (abs S.Lo.X < 1.005 and then abs S.Hi.X < 1.005 and then abs S.Lo.Y < 0.51 and then abs S.Hi.Y < 0.51
         and then S.Lo.Z > Bed_M - 0.001);

      procedure Draw (Angle : Float; Cargo : Rack_Cargo; Secured : Boolean := False) is
      begin
         CF.Begin_Frame;
         CP.Put_Packs (Origin, Angle, Baggage => False, Cask => True, Secured => Secured, Cargo => Cargo);
      end Draw;

      --  Count the boxes before every trip. Ropes, rods, the cask and pot
      --  would add to them, a piece left behind or drawn twice as well.
      function Unloads (Start : Rack_Cargo) return Boolean is
         Left : Rack_Cargo := Start;
         function Due return Natural is
            Timber : constant Boolean := (for some K in Pail_1 .. Lower_Sill => Left (K));
            Spares : constant Boolean := (for some K in Roll_1 .. Spoon_Bundle => Left (K));
            Sum : Natural := (if not Spares then 0 elsif Timber then Shut else Open);
         begin
            for K in Pail_1 .. Lower_Sill loop
               if Left (K) then
                  Sum := Sum + Own (K);
               end if;
            end loop;
            return Sum;
         end Due;
      begin
         for K in Rack_Load loop
            Draw (0.2, Left);
            if CF.Box_Count /= Due then
               return False;
            end if;
            Left (K) := False;
         end loop;
         Draw (0.2, Left);
         return CF.Box_Count = 0;
      end Unloads;
   begin
      for Step in 0 .. 7 loop
         declare
            Angle : constant Float := 0.2 + Float (Step) * Ada.Numerics.Pi / 4.0;
            Fw : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
            Place : array (Rack_Load) of Span;
            Timber, Chest, Cask, Pot : Span;
         begin
            for K in Rack_Load loop
               CF.Begin_Frame;
               CP.Put_Rack_Load (Origin, Angle, K);
               Own (K) := CF.Box_Count;
               declare
                  S : constant Span := Drawn (Angle);
                  Palm : constant Vec3 := Origin + (0.0, 0.0, Rack_Grip (K));
                  Aside : constant Vec3 := (if K in Pail_1 .. Pail_4 then (0.0, 0.0, 0.0) else Fw * Hand_M);
               begin
                  Size (K) := S.Hi - S.Lo;
                  Seated (K) := Seated (K) and then abs S.Lo.Z < 0.002 and then abs (S.Lo.X + S.Hi.X) < 0.01
                    and then abs (S.Lo.Y + S.Hi.Y) < 0.01;
                  Gap (K) := Float'Max (Gap (K), Float'Max (Reach (Palm - Aside), Reach (Palm + Aside)));
               end;
               CF.Begin_Frame;
               CP.Put_Rack_Load (Rack_At (Origin, Angle, K), Angle, K);
               Place (K) := Drawn (Angle);
            end loop;

            Draw (Angle, [others => True], Secured => True);
            Cask := Drawn (Angle, Look => CP.Barrel (False));
            Pot := Drawn (Angle, Look => CP.Pot (False));
            Draw (Angle, [Lower_Sill | Roll_1 => True, others => False]);
            Chest := Drawn (Angle, First => Own (Lower_Sill));
            Shut := CF.Box_Count - Own (Lower_Sill);
            for K in Pail_1 .. Lower_Sill loop
               if K >= Outer_Posts then
                  Timber := Cover (Timber, Place (K));
               end if;
               --  Whatever leaves later is still there to carry it.
               Bedded := Bedded and then Inside (Place (K))
                 and then (if K = Lower_Sill then Place (K).Lo.Z < Bed_M + 0.001
                           else (for some J in Rack_Load'Succ (K) .. Lower_Sill => Rests (Place (K), Place (J))));
               Apart := Apart and then not Meet (Place (K), Chest) and then not Meet (Place (K), Cask)
                 and then (for all J in Pail_1 .. Lower_Sill => J = K or else not Meet (Place (J), Place (K)));
            end loop;
            Bedded := Bedded and then Inside (Chest) and then Inside (Cask)
              and then Timber.Lo.X > -0.341 and then Timber.Hi.X < 0.961 and then Timber.Lo.Y > 0.049
              and then Timber.Hi.Y < 0.501 and then Timber.Hi.Z < Bed_M + 0.301;
            Apart := Apart and then not Meet (Chest, Cask) and then Pot.Hi.Y < -0.55
              and then abs Pot.Lo.X < 0.20 and then abs Pot.Hi.X < 0.20;

            --  With the timber gone the lid is up.
            Draw (Angle, [Roll_1 => True, others => False]);
            Open := CF.Box_Count;
            for K in Roll_1 .. Spoon_Bundle loop
               Lifts := Lifts and then (for all J in 0 .. Open - 1 => not Meet (Place (K), Extent (J, Angle)));
            end loop;
         end;
      end loop;

      for K in Rack_Load loop
         Check (Seated (K) and then Gap (K) < 0.02 and then Size (K).X < Room (K).X + 0.003
                and then Size (K).Y < Room (K).Y + 0.003 and then Size (K).Z < Room (K).Z + 0.003,
                K'Image & " " & Img (Size (K).X, 3) & " x " & Img (Size (K).Y, 3) & " x " & Img (Size (K).Z, 3)
                & " m, palms " & Img (Rack_Grip (K), 3) & " m up and" & Integer'Image (Integer (Gap (K) * 1000.0))
                & " mm from it");
      end loop;
      Check (Bedded, "pails and timber lie between the boards, each held up by what leaves after it");
      Check (Apart, "no load runs through another, the chest or the cask, and the pot hangs outside");
      Check (Open > 0 and then Lifts, "the spares rise out of the open chest clear of its lid");
      Check (Shut > 0 and then Shut /= Open and then Unloads ([others => True])
             and then Unloads ([Axe_Bundle .. Spoon_Bundle => False, others => True]),
             "each trip removes its own load, the last spare takes the chest and the bed is bare");
      declare
         Full : constant Manifest :=
           Pack (Salt_Lb => 240, Rations => 60, Grain => 60, Seeds => 20, People => 27, Tents => 7,
                 Kit => Castle.Equipment.Opening, Cask => True);
         Dry : constant Manifest :=
           Pack (Salt_Lb => 240, Rations => 60, Grain => 60, Seeds => 20, People => 27, Tents => 7,
                 Kit => Castle.Equipment.Opening, Cask => False);
      begin
         Check (Full = Manifest'[Provisions => (260_460, 744, 98), Implements => (213_300, 1_380, 184),
                                 Baggage => (346_000, 2_360, 248)]
                and then Dry (Implements) = Castle.Caravan.Load'(189_300, 1_135, 184)
                and then Choose (Full) = Train'[Handy_Cart, Handy_Cart, Long_Cart] and then Fewest (Full) = 3,
                "tableware with the provisions and the rack on the kit cart,"
                & Natural'Image (Limit (Handy_Cart).Litres - Full (Implements).Litres) & " litres to spare");
      end;
   end Inspect_Rack;
begin
   for Step in 0 .. 7 loop
      declare
         A : constant Float := Float (Step) * Ada.Numerics.Pi / 4.0;
      begin
         for Count in 1 .. 16 loop
            Inspect (A, [CP.Timber => Count, others => 0], True, True);
            Inspect (A, [CP.Timber => Count, others => 0], False, False, Salt => 6);
         end loop;
         for Salt in 1 .. 6 loop
            Inspect (A, CP.Empty_Bed, False, True, Salt => Salt);
            Inspect (A, CP.Empty_Bed, False, False, Salt => Salt);
         end loop;
         for Left in 0 .. 6 loop
            Inspect (A, [CP.Bread_Load => Left, CP.Sowing_Load => 2, CP.Garden_Load => 1, others => 0],
                     False, True, Salt => 6);
         end loop;
         Inspect (A, [CP.Timber => 15, others => 0], True, True, CP.On_Pad);
         Inspect (A, [CP.Timber => 10, CP.Bundled_Straw => 3, CP.Berry_Load => 2, others => 0],
                  True, True, CP.On_Pad);
         Inspect (A, [CP.Timber => 8, others => 0], False, False, CP.In_Transfer);
         Inspect (A, [CP.Fieldstones => 64, others => 0], True, True);
         Inspect (A, [CP.Bundled_Straw => 16, others => 0], True, True);
         for N in 1 .. 5 loop
            Inspect (A, [CP.Bundled_Straw => 4, CP.Bagged => 1, others => 0], True, True, Last_Tie => Float (N) / 6.0);
         end loop;
         Inspect (A, [CP.Fieldstones => 7, CP.Timber => 5, CP.Bundled_Straw => 8, others => 0], True, True);
         Inspect (A, [CP.Folded_Hides => 2, CP.Fieldstones => 0, CP.Timber => 0, CP.Bundled_Straw => 0,
                      others => 2], True, False);
      end;
   end loop;
   Check (Counts, "cart holds the recorded goods and one crock where due," & Pieces'Image & " items");
   Check (Clearance, "cargo stays between the boards, clear of the kit and pad in" & Scenes'Image & " loads");
   Check (Supported, "partial straw ties set the height of the next load and its landing");
   Check (Ties, "two ropes secure high loads and come off for handling");
   Inspect_Rack;
end Check_Freight;
