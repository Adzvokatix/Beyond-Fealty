with Castle.Climate;

package body Castle.Arable is
   D : constant := 0.707_106_781_186_547_5;
   Axes : constant array (Bearing) of Vec3 :=
     [(1.0, 0.0, 0.0), (D, D, 0.0), (0.0, 1.0, 0.0), (-D, D, 0.0),
      (-1.0, 0.0, 0.0), (-D, -D, 0.0), (0.0, -1.0, 0.0), (D, -D, 0.0)];
   function Along (Way : Bearing) return Vec3 is (Axes (Way));
   function Across (Way : Bearing) return Vec3 is (Axes ((Way + 2) mod 8));

   --  Turn back at each headland. Patch numbers start at zero.
   function Metre (S : Strip; Patch : Natural) return Natural is
      Run : constant Positive := Metres_Per_Bay * S.Bays;
      Row : constant Natural := Patch / Run;
      Pos : constant Natural := Patch mod Run;
   begin
      return (if Row mod 2 = 0 then Pos else Run - 1 - Pos);
   end Metre;

   function Section (S : Strip; Patch : Natural) return Positive is
     (1 + Metre (S, Patch) / Metres_Per_Bay);

   function Row_Centre (S : Strip; Patch : Natural) return Vec3 is
     (Point (S, Float (Metre (S, Patch)) + 0.5 - Length_M (S) / 2.0,
             Float (Patch / (Metres_Per_Bay * S.Bays)) + 0.5 - Width_M / 2.0));

   --  Project once from the strip origin. Measuring half a metre from
   --  independently rounded centres can skip a whole diagonal of blocks.
   function Patch_At (S : Strip; P : Vec3) return Natural is
      Run : constant Positive := Metres_Per_Bay * S.Bays;
      Q   : constant Vec3 := P - S.Centre;
      Col : constant Integer := Integer (Float'Floor (Dot (Q, Along (S.Way)) + Length_M (S) * 0.5));
      Row : constant Integer := Integer (Float'Floor (Dot (Q, Across (S.Way)) + Width_M * 0.5));
   begin
      if Row not in 0 .. Metres_Across - 1 or else Col not in 0 .. Run - 1 then
         return Area (S);
      end if;
      return Row * Run + (if Row mod 2 = 0 then Col else Run - 1 - Col);
   end Patch_At;

   --  Cross a prepared section with the pouch. Scatter from one
   --  pace to the next, then start the following section at this end.
   function Cast_Point (S : Strip; Pass : Natural) return Vec3 is
      V : constant Float := Float (Pass) + 0.5 - Width_M / 2.0;
   begin
      return Point (S, (Float (S.Bed.Sown) + 0.5) * Bay_M - Length_M (S) / 2.0,
                    (if S.Bed.Sown mod 2 = 0 then V else -V));
   end Cast_Point;

   function Inside (S : Strip; P : Vec3; Margin : Float := 0.0) return Boolean is
     (abs Dot (P - S.Centre, Along (S.Way)) <= Length_M (S) / 2.0 + Margin
      and then abs Dot (P - S.Centre, Across (S.Way)) <= Width_M / 2.0 + Margin);

   --  A clear balk between neighbours, even across a pair of different
   --  bearings. Test the two axes of each strip, including the narrow ends.
   function Overlap (A, B : Strip) return Boolean is
      function Reach (S : Strip; Axis : Vec3) return Float is
        (Length_M (S) / 2.0 * abs Dot (Along (S.Way), Axis) + Width_M / 2.0 * abs Dot (Across (S.Way), Axis));
      function Clear (Axis : Vec3) return Boolean is
        (abs Dot (B.Centre - A.Centre, Axis) >= Reach (A, Axis) + Reach (B, Axis) + 0.75);
   begin
      return not (Clear (Along (A.Way)) or else Clear (Across (A.Way))
                  or else Clear (Along (B.Way)) or else Clear (Across (B.Way)));
   end Overlap;

   --  Intersect a road or a row of a zone with the whole rectangle.
   function Crosses (S : Strip; A, B : Vec3; Margin : Float) return Boolean is
      U : constant Vec3 := Along (S.Way);
      V : constant Vec3 := Across (S.Way);
      N : constant Vec3 := (A.Y - B.Y, B.X - A.X, 0.0);
      X : constant Float := Length_M (S) / 2.0 + Margin;
      Y : constant Float := Width_M / 2.0 + Margin;
      function Outside (Axis : Vec3; R : Float) return Boolean is
         L : constant Float := Dot (A - S.Centre, Axis);
         H : constant Float := Dot (B - S.Centre, Axis);
      begin
         return (L < -R and then H < -R) or else (L > R and then H > R);
      end Outside;
   begin
      return not Outside (U, X) and then not Outside (V, Y)
        and then abs Dot (A - S.Centre, N) <= X * abs Dot (U, N) + Y * abs Dot (V, N);
   end Crosses;

   Season : constant := Castle.Climate.Days_Per_Season;
   Year   : constant := Castle.Climate.Days_Per_Year;
   Last_Sowing : constant := Season + 5;
   function Crop_Year (Day : Natural) return Natural is ((Day + 2 * Season) / Year);

   function Per_Bay (Crop : Crop_Kind; Short : Boolean; Dressed : Boolean := False) return Yield is
      --  A dressed section retains part of a dry harvest. The seed
      --  return and the number of sheaves still follow the weather.
      Gross : constant Natural := (if not Short then 6 elsif Dressed then 5 else 4);
   begin
      case Crop is
         when Bare  => return (0, 0, 0);
         when Roots => return (Gross, 2, 0);
         when Corn  => return ((Gross - 1) * Handfuls_Per_Measure, 1, (if Short then 3 else 4));
      end case;
   end Per_Bay;

   function Next_Bay (S : Strip) return Natural is
   begin
      for I in 1 .. S.Bays loop
         if not S.Dressed (I) then
            return I;
         end if;
      end loop;
      return 0;
   end Next_Bay;

   function Ripe_Day (Crop : Crop_Kind; Sown : Natural) return Natural is
     (case Crop is
         when Bare  => Natural'Last,
         when Roots => Sown + Season,
         when Corn  => Crop_Year (Sown) * Year + 2 * Season - 4);

   function Ripe (S : Strip; Day : Natural) return Boolean is
     (S.Bed.Reaped < S.Bed.Sown * Area_Per_Bay and then
        Day >= Ripe_Day (S.Bed.Crop, S.Bed.When_Sown (S.Bed.Reaped / Area_Per_Bay + 1)));

   function Reap_Point (S : Strip; Patch : Natural) return Vec3 is
      Row : constant Natural := (Patch mod Area_Per_Bay) / Metres_Per_Bay;
      I : constant Natural := Patch mod Metres_Per_Bay;
      X : constant Natural := Patch / Area_Per_Bay * Metres_Per_Bay
        + (if Row mod 2 = 0 then I else Metres_Per_Bay - 1 - I);
   begin
      return Point (S, Float (X) + 0.5 - Length_M (S) / 2.0, Float (Row) + 0.5 - Width_M / 2.0);
   end Reap_Point;

   --  Inverse for the renderer, which visits patches in tillage order.
   function Reap_Order (S : Strip; Patch : Natural) return Natural is
      Row : constant Natural := Patch / (Metres_Per_Bay * S.Bays);
      I : constant Natural := Metre (S, Patch) mod Metres_Per_Bay;
   begin
      return (Section (S, Patch) - 1) * Area_Per_Bay + Row * Metres_Per_Bay
        + (if Row mod 2 = 0 then I else Metres_Per_Bay - 1 - I);
   end Reap_Order;

   function Growth (Crop : Crop_Kind; Sown, Day : Natural) return Float is
      Today : constant Natural := Day mod Year;
   begin
      if Crop = Bare or else Day <= Sown then
         return 0.0;
      elsif Day >= Ripe_Day (Crop, Sown) then
         return 1.0;
      elsif Crop = Roots then
         return 0.10 + 0.84 * Float (Day - Sown) / Float (Season);
      elsif Sown mod Year >= 2 * Season then
         if Today >= 2 * Season then
            return Float'Min (0.20, 0.06 * Float (Day - Sown));
         end if;
         return 0.20 + 0.77 * Float (Today) / Float (2 * Season - 4);
      end if;
      return 0.08 + 0.90 * Float (Day - Sown) / Float (Ripe_Day (Crop, Sown) - Sown);
   end Growth;

   function Summer_No (Day : Natural) return Positive is (Day / Year + 1);

   function Hay_Count (S : Strip) return Natural is
     (if S.Cut.Green = 0 then 0 elsif 2 * S.Cut.Green <= Area (S) then 1 else 2);

   --  Do not let crossing the autumn boundary erase the last job
   --  of summer. A newly founded autumn farm has no prior fallow.
   function Needs_Cut (H : Holding; N : Number; Day : Natural) return Boolean is
      S : Strip renames H.Strips (N);
      C : constant Course := Phase (H, N, Day);
   begin
      return (S.Cut.Summer > 0 and then not S.Cut.Cleared)
        or else (S.Bed.Sown = 0 and then
          (C = Fallow or else (C = Winter_Grain and then H.Year < Crop_Year (Day)
                               and then Day mod Year in 2 * Season .. 3 * Season - 1
                               and then S.Bed.Turned = 0 and then S.Cut.Summer < Summer_No (Day))));
   end Needs_Cut;

   function Meadow_Work (H : Holding; N : Number; Day, Second : Natural) return Plan is
      S : Strip renames H.Strips (N);
   begin
      if S.Cut.Summer > 0 and then not S.Cut.Cleared then
         return (if S.Cut.Mown < Area (S) then Closing_Cut
                 elsif Second < S.Cut.Dry_At then Curing_Hay else Gather_Hay);
      elsif S.Cut.Summer = Summer_No (Day) then
         return Stubble;
      elsif Day mod Year in 2 * Season - 4 .. 2 * Season - 1
        or else (Day mod Year in 2 * Season .. 3 * Season - 1 and then Phase (H, N, Day) = Winter_Grain)
      then
         --  Only the outgoing fallow owes a late cut. A strip just
         --  cleared of roots rests through autumn and winter.
         return Closing_Cut;
      end if;
      return Rest_Grass;
   end Meadow_Work;

   function Start (Day : Natural) return Holding is
      Today : constant Natural := Day mod Year;
   begin
      return (Year => Crop_Year (Day),
              First => (if Today <= Last_Sowing or else Today >= 3 * Season then Spring_Crop
                        elsif Today < 2 * Season then Fallow else Winter_Grain),
              others => <>);
   end Start;

   function Phase (H : Holding; N : Number; Day : Natural) return Course is
     (Course'Val ((Course'Pos (H.First) + N - 1 + Crop_Year (Day) - H.Year) mod 3));

   function Next_Work (C : Course; Day, Grain, Seed : Natural; Prefer_Grain : Boolean := False) return Plan is
      Today : constant Natural := Day mod Year;
   begin
      case C is
         when Spring_Crop =>
            if Today > Last_Sowing then
               return Wait_For_Spring;
            elsif Grain > 0 and then Today < Season and then (Prefer_Grain or else Seed = 0) then
               return Spring_Grain;
            elsif Seed > 0 then
               return Quick_Vegetables;
            end if;
         when Winter_Grain =>
            if Today not in 2 * Season .. 3 * Season - 1 then
               return Wait_For_Autumn;
            elsif Grain > 0 then
               return Autumn_Grain;
            end if;
         when Fallow =>
            return (if Today in 2 * Season - 4 .. 2 * Season - 1 then Closing_Cut else Rest_Grass);
      end case;
      return Missing_Seed;
   end Next_Work;

   function Advice (Work : Plan) return String is
     (case Work is
         when Quick_Vegetables => "Sow vegetables",
         when Spring_Grain     => "Sow spring grain",
         when Autumn_Grain     => "Sow winter grain",
         when Growing_Roots    => "Vegetables sown",
         when Growing_Corn     => "Grain sown",
         when Missing_Seed     => "Waiting for seed",
         when Wait_For_Spring  => "Spring sowing",
         when Wait_For_Autumn  => "Next spring crop",
         when Rest_Grass       => "Fallow grass",
         when Closing_Cut      => "Cut for hay",
         when Curing_Hay       => "Hay drying",
         when Gather_Hay       => "Bring hay in",
         when Stubble          => "Cut and cleared",
         when Lift_Roots       => "Lift vegetables",
         when Reap_Grain       => "Reap grain",
         when Harvested        => "Harvest in");
end Castle.Arable;
