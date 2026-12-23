with Ada.Numerics;
with Ada.Numerics.Elementary_Functions; use Ada.Numerics.Elementary_Functions;
with Castle.Blocks;
with Castle.Deer;
with Castle.Deer_Habitat;
with Castle.Deer_Ranges;
with Castle.Dims;
with Castle.World_Blocks;

package body Castle.Hunting_Grounds is
   package H renames Castle.Herds;
   package Land renames Castle.Deer_Habitat;
   package Ranges renames Castle.Deer_Ranges;
   package Nav renames Castle.Nav;
   use type Castle.Deer.Class;
   use type Nav.Outcome;

   Spread_M : constant := 8.0;   --  as in Herds.Meet
   Quiet_M : constant := H.Fear_M + Spread_M;

   function Feedback (V : Verdict) return String is
     (case V is
         when Huntable      => "Game in reach of the lodge",
         when Scout         => "Deer nearby. Visit their clearing first",
         when No_Game       => "No game in reach on known ground",
         when Too_Few       => "Leave the herd to recover",
         when Fawn          => "Spare the fawns",
         when Last_Doe      => "Keep a doe to raise future fawns",
         when Claimed       => "A hunter is following this herd",
         when In_Flight     => "Wait for the herd to settle",
         when At_Limit      => "No room to follow another herd",
         when Outside_Range => "Beyond the lodge's hunting ground",
         when Not_Held      => "Beyond the known walking ground",
         when Square_Only   => "Hunt from the square in this settlement",
         when No_Approach   => "No quiet approach to this clearing",
         when Arrived       => "The lodge is in reach",
         when No_Arrival    => "No safe approach to the hunting lodge",
         when No_Exit       => "No way home found from this lodge");

   function Distance_2 (A, B : Vec3) return Float is
     ((A.X - B.X) ** 2 + (A.Y - B.Y) ** 2);

   function Nearby_Clearing (Id : Natural; Lodge : Vec3) return Boolean is
     (Id in Land.Site_Id and then Ranges.Ready and then Ranges.Occupied (Id)
      and then Distance_2 (Ranges.Centre (Id), Lodge) <= (H.Range_M + Spread_M) ** 2);

   --  As in Herds.Known, with a further check that the stack is in
   --  memory. Looking at more land must never widen this region.
   function Held (P : Vec3; Within : Castle.Nav.Region) return Boolean is
      Side : constant := Float (Castle.Nav.Cells_Per_Stack) * Castle.Nav.Cell_M;
      SX, SY : Integer;
   begin
      if not (P.X >= 0.0 and then P.Y >= 0.0 and then P.X < Float (Castle.Dims.Size_M)
              and then P.Y < Float (Castle.Dims.Size_M)) then
         return False;
      end if;
      SX := Integer (Float'Floor (P.X / Side));
      SY := Integer (Float'Floor (P.Y / Side));
      return (Within.Stacks = 0 or else
              (SX - Within.SX) ** 2 + (SY - Within.SY) ** 2 <= Within.Stacks ** 2)
        and then (Within.R <= 0.0 or else (P.X - Within.X) ** 2 + (P.Y - Within.Y) ** 2 <= Within.R ** 2)
        and then Castle.World_Blocks.Ground_Version (SX, SY) /= 0;
   end Held;

   --  Count the whole family for protection, including members beyond
   --  the lodge circle. Only inspect ground under local candidates.
   type Family is record
      Living, Does, Breeders : Natural := 0;
      Busy, Fleeing : Boolean := False;
   end record;
   type Groups is array (1 .. H.Max_Herds) of Family;

   function Current (Busy : Claims) return Groups is
      List : Groups;
   begin
      for K in 1 .. H.Deer_Slots loop
         if H.Alive (K) then
            declare
               G : Family renames List (H.Herd_Of (K));
            begin
               G.Living := G.Living + 1;
               if H.Class_Of (K) = Castle.Deer.Doe then
                  G.Does := G.Does + 1;
                  if H.Breeding_Doe (K) then
                     G.Breeders := G.Breeders + 1;
                  end if;
               end if;
               G.Busy := G.Busy or else Busy (K);
               G.Fleeing := G.Fleeing or else H.In_Panic (K);
            end;
         end if;
      end loop;
      return List;
   end Current;

   function Permission (K : Positive; G : Family; Spare_Last : Natural) return Verdict is
     (if H.Class_Of (K) = Castle.Deer.Fawn then Fawn
      elsif G.Living <= Spare_Last then Too_Few
      elsif H.Class_Of (K) = Castle.Deer.Doe and then
        (G.Does = 1 or else (G.Breeders = 1 and then H.Breeding_Doe (K))) then Last_Doe
      elsif G.Busy then Claimed
      elsif G.Fleeing then In_Flight
      else Huntable);

   function Assess
     (K : Positive; Lodge : Vec3; Within : Castle.Nav.Region;
      Spare_Last : Natural; Busy : Claims := No_Claims) return Verdict is
   begin
      if not H.World_Deer or else not Ranges.Ready then
         return Square_Only;
      elsif K > H.Deer_Slots or else not H.Alive (K) then
         return No_Game;
      elsif not Held (Lodge, Within) then
         return Not_Held;
      elsif Distance_2 (H.Where (K), Lodge) > H.Range_M ** 2 then
         return Outside_Range;
      elsif not Held (H.Where (K), Within) then
         return Not_Held;
      end if;
      return Permission (K, Current (Busy) (H.Herd_Of (K)), Spare_Last);
   end Assess;

   function Has_Room return Boolean is
      Free : Natural := H.Max_Deer - H.Deer_Slots;
   begin
      if H.Herd_Count = H.Max_Herds then
         return False;
      end if;
      for K in 1 .. H.Deer_Slots loop
         exit when Free >= Land.Initial_Size;
         if not H.Alive (K) then
            Free := Free + 1;
         end if;
      end loop;
      return Free >= Land.Initial_Size;
   end Has_Room;

   function Cell (X : Float) return Integer is (Integer (Float'Floor (X / Nav.Cell_M)));

   function Dry_Floor (P : Vec3; For_Deer : Boolean := False) return Float is
      Floors : Nav.Floor_List;
      N : Natural;
      Best : Float := -1.0;
   begin
      Nav.Floors_At (Cell (P.X), Cell (P.Y), N, Floors);
      for I in 1 .. N loop
         declare
            F : Nav.Floor renames Floors (I);
            Z : constant Float := Float (F.Z) * 0.25;
         begin
            if F.Speed > 0.0 and then F.Water = 0 and then F.Head >= Nav.Head_B
              and then (not For_Deer or else Z - P.Z in -Float (Nav.Drop_B) * 0.25 .. Float (Nav.Climb_B) * 0.25)
              and then (Best < 0.0 or else abs (Z - P.Z) < abs (Best - P.Z))
            then
               Best := Z;
            end if;
         end;
      end loop;
      return Best;
   end Dry_Floor;

   --  Found can mean a substitute cell up to three metres away.
   --  A moving hunter can be part-way up a step at the start.
   function Exact (Way : Nav.Route; Origin, Goal : Vec3; Within : Nav.Region) return Boolean is
     (Way.Result = Nav.Found and then Way.N > 0 and then Way.Pts (Way.N).P = Goal
      and then Way.Pts (1).P.X = Origin.X and then Way.Pts (1).P.Y = Origin.Y
      and then abs (Way.Pts (1).P.Z - Origin.Z) <= Float (Nav.Climb_B) * 0.25
      and then (for all K in 1 .. Way.N => Held (Way.Pts (K).P, Within)));

   procedure Arrive
     (Lodge, Origin, Home : Vec3; Within : Castle.Nav.Region;
      Result : out Watch; Way : out Castle.Nav.Route; Budget : Positive := 24_000;
      Clear : access function (P : Vec3) return Boolean := null;
      Weight : Float := Castle.Nav.Heuristic_Weight) is
      Left : Natural := Budget;
      Tries : Natural := 0;
      --  The 10 m box has a path outside it. Sample both square
      --  and diagonal lots. Break ties by direction, independent of
      --  which hunter was dispatched.
      type Ring is (Middle, Near, Rim);
      Cardinal : constant array (Ring) of Float := [Middle => 0.0, Near => 1.5, Rim => 5.5];
      Diagonal : constant array (Ring) of Float := [Middle => 0.0, Near => 1.0, Rim => 4.0];
      Best : Vec3;
      Distance : Float;

      procedure Consider (P : Vec3) is
         Q : Vec3 := P;
         D : constant Float := Distance_2 (P, Home);
      begin
         if D >= Distance then
            return;
         end if;
         --  A plan within one cell ends at the original feet.
         if Cell (Origin.X) = Cell (P.X) and then Cell (Origin.Y) = Cell (P.Y) then
            Q := Origin;
         end if;
         if not Held (Q, Within) or else Nav.Kept_At (Q.X, Q.Y) then
            return;
         end if;
         Q.Z := Dry_Floor (Q);
         if Q.Z > 0.0 and then abs (Q.Z - Lodge.Z) <= Float (Nav.Climb_B) * 0.25
           and then Castle.World_Blocks.Block_At
             (Integer (Float'Floor (Q.X * 4.0)), Integer (Float'Floor (Q.Y * 4.0)),
              Integer (Q.Z * 4.0) - 1).Mat not in Castle.Blocks.Trunk
           and then (Clear = null or else Clear (Q))
         then
            Best := Q;
            Distance := D;
         end if;
      end Consider;
   begin
      Way := (others => <>);
      Result := (Status => No_Arrival, others => <>);
      if not Held (Lodge, Within) or else not Held (Origin, Within) or else not Held (Home, Within) then
         Result.Status := Not_Held;
         return;
      elsif Lodge.Z not in 0.0 .. Float (Castle.Dims.Height_M)
        or else Origin.Z not in 0.0 .. Float (Castle.Dims.Height_M)
        or else Home.Z not in 0.0 .. Float (Castle.Dims.Height_M)
      then
         return;
      end if;
      for R in Ring loop
         exit when Left < 2 or else Tries = 2;
         Distance := Float'Last;
         if R = Middle then
            Consider (Lodge);
         else
            for I in -1 .. 1 loop
               for J in -1 .. 1 loop
                  if I /= 0 or else J /= 0 then
                     declare
                        D : constant Float := (if I = 0 or else J = 0 then Cardinal (R) else Diagonal (R));
                     begin
                        Consider (Lodge + (D * Float (I), D * Float (J), 0.0));
                     end;
                  end if;
               end loop;
            end loop;
         end if;
         if Distance < Float'Last then
            Tries := Tries + 1;
            --  Keep at least half the remaining budget for the way
            --  back. Down a ledge is no guarantee of a climb up it.
            Way := Nav.Plan (Origin, Best, Within => Within, Budget => Left / 2, Refuse => True, Weight => Weight);
            Left := Left - Nav.Last_Stats.Looked_At;
            if Exact (Way, Origin, Best, Within) then
               declare
                  Back : constant Nav.Route :=
                    Nav.Plan (Best, Home, Within => Within, Budget => Left, Refuse => True, Weight => Weight);
               begin
                  Left := Left - Nav.Last_Stats.Looked_At;
                  if Exact (Back, Best, Home, Within) and then Back.Pts (1).P = Best then
                     Result := (Arrived, Best);
                     return;
                  end if;
               end;
               Result.Status := No_Exit;
            end if;
         end if;
      end loop;
      Way := (others => <>);
   end Arrive;

   type Lead is record
      Status : Verdict := No_Game;
      Living, Fawns : Natural := 0;
   end record;

   --  The inexpensive survey never reads walking cells. Before
   --  actually sending someone, check for edits under the family.
   function Read_Lead
     (Id : Land.Site_Id; Lodge : Vec3; Hours : Long_Float; Within : Nav.Region;
      Spare_Last : Natural; Check_Feet : Boolean) return Lead is
      P : constant Vec3 := Ranges.Centre (Id);
      R : Lead;
   begin
      if H.In_Contact (Id) then
         return (Status => No_Game, others => <>);
      elsif not Nearby_Clearing (Id, Lodge) then
         return (Status => Outside_Range, others => <>);
      elsif not Held (P, Within) then
         return (Status => Not_Held, others => <>);
      elsif Check_Feet and then Dry_Floor (P, For_Deer => True) < 0.0 then
         return (Status => No_Approach, others => <>);
      end if;
      --  As at first contact, the whole group needs held ground.
      --  The two original mature does are still present.
      for I in Land.Member_Id loop
         declare
            A : constant Ranges.Animal := Ranges.At_Hour (Id, I, Hours);
         begin
            if not Held (A.Feet, Within) then
               return (Status => Not_Held, others => <>);
            elsif Check_Feet and then Dry_Floor (A.Feet, For_Deer => True) < 0.0 then
               return (Status => No_Approach, others => <>);
            elsif Distance_2 (A.Feet, Lodge) <= H.Range_M ** 2 then
               R.Living := R.Living + 1;
               if Ranges.Class_At (A.Male, A.Born, Hours) = Castle.Deer.Fawn then
                  R.Fawns := R.Fawns + 1;
               end if;
            end if;
         end;
      end loop;
      R.Status :=
        (if R.Living = 0 then Outside_Range
         elsif Land.Initial_Size <= Spare_Last then Too_Few
         elsif R.Living = R.Fawns then Fawn
         elsif not Has_Room then At_Limit
         else Scout);
      return R;
   end Read_Lead;

   function Survey
     (Lodge : Vec3; Hours : Long_Float; Within : Castle.Nav.Region;
      Spare_Last : Natural; Busy : Claims := No_Claims) return Report is
      Result : Report;
      List : Groups;
      Seen, Open : array (List'Range) of Boolean := [others => False];
      Best, Near : Float := Float'Last;
      Reasons : array (Verdict) of Boolean := [others => False];

      procedure Clearing (Id : Land.Site_Id) is
         L : constant Lead := Read_Lead (Id, Lodge, Hours, Within, Spare_Last, Check_Feet => False);
         D : constant Float := Distance_2 (Ranges.Centre (Id), Lodge);
      begin
         if L.Living = 0 then
            return;
         end if;
         Result.Families := Result.Families + 1;
         Result.Undisturbed := Result.Undisturbed + 1;
         Result.In_Reach := Result.In_Reach + L.Living;
         Result.Fawns := Result.Fawns + L.Fawns;
         Reasons (L.Status) := True;
         if L.Status = Too_Few then
            Result.Depleted := Result.Depleted + 1;
         elsif L.Status = Scout and then D < Near then
            Near := D;
            Result.Clearing := Id;
         end if;
      end Clearing;
   begin
      if not H.World_Deer or else not Ranges.Ready then
         Result.Status := Square_Only;
         return Result;
      elsif not Held (Lodge, Within) then
         Result.Status := Not_Held;
         return Result;
      end if;
      List := Current (Busy);
      for K in 1 .. H.Deer_Slots loop
         if H.Alive (K) then
            declare
               P : constant Vec3 := H.Where (K);
               D : constant Float := Distance_2 (P, Lodge);
               Index : constant Positive := H.Herd_Of (K);
            begin
               if D <= H.Range_M ** 2 and then Held (P, Within) then
                  declare
                     V : constant Verdict := Permission (K, List (Index), Spare_Last);
                  begin
                     Seen (Index) := True;
                     Result.In_Reach := Result.In_Reach + 1;
                     Reasons (V) := True;
                     if V = Fawn then
                        Result.Fawns := Result.Fawns + 1;
                     elsif V = Huntable then
                        Open (Index) := True;
                        if D < Best then
                           Best := D;
                           Result.Target := K;
                        end if;
                     end if;
                  end;
               end if;
            end;
         end if;
      end loop;
      for I in 1 .. H.Herd_Count loop
         --  Even an empty family owns its clearing. Never repopulate
         --  it or count living deer at a home the herd has left.
         if List (I).Living = 0 then
            declare
               P : constant Vec3 := Ranges.Centre (H.Home_Of (I));
            begin
               Seen (I) := Distance_2 (P, Lodge) <= H.Range_M ** 2 and then Held (P, Within);
            end;
         end if;
         if Seen (I) then
            Result.Families := Result.Families + 1;
            if List (I).Living <= Spare_Last then
               Result.Depleted := Result.Depleted + 1;
            elsif Open (I) then
               Result.Available := Result.Available + 1;
            end if;
         end if;
      end loop;
      --  Include the same margin for grazing as Herds.Meet.
      Ranges.Nearby (Lodge.X, Lodge.Y, H.Range_M + Spread_M, Clearing'Access);
      Result.Status :=
        (if Result.Target /= 0 then Huntable
         elsif Result.Clearing /= 0 then Scout
         elsif Reasons (At_Limit) then At_Limit
         elsif Reasons (Claimed) then Claimed
         elsif Reasons (In_Flight) then In_Flight
         elsif Reasons (Last_Doe) then Last_Doe
         elsif Result.Depleted > 0 then Too_Few
         elsif Reasons (Fawn) then Fawn
         else No_Game);
      return Result;
   end Survey;

   function Visit
     (Id : Natural; Lodge : Vec3; Hours : Long_Float;
      Within : Nav.Region; Spare_Last : Natural) return Verdict is
   begin
      if not H.World_Deer or else not Ranges.Ready then
         return Square_Only;
      elsif Id not in Land.Site_Id or else not Ranges.Occupied (Id) then
         return No_Game;
      elsif not Held (Lodge, Within) then
         return Not_Held;
      end if;
      return Read_Lead (Id, Lodge, Hours, Within, Spare_Last, Check_Feet => True).Status;
   end Visit;

   function In_Place (P, Lodge, Centre : Vec3) return Boolean is
     (Distance_2 (P, Lodge) <= H.Range_M ** 2
      and then Distance_2 (P, Centre) in Quiet_M ** 2 .. H.Encounter_M ** 2);

   --  Herds.Can_Walk_Off uses the herd simulation's own region. Only
   --  ask it here when its entire small search fits the caller's patch.
   --  At an edge the usual check at first contact still makes the decision.
   function Can_Check_Exit (P : Vec3; Within : Nav.Region) return Boolean is
      Pad : constant := H.Leave_M + Nav.Cell_M;
   begin
      for I in -1 .. 1 loop
         for J in -1 .. 1 loop
            if not Held (P + (Float (I) * Pad, Float (J) * Pad, 0.0), Within) then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Can_Check_Exit;

   function Recheck
     (Id : Natural; Lodge, Feet : Vec3; Hours : Long_Float;
      Within : Castle.Nav.Region; Spare_Last : Natural) return Verdict is
      V : constant Verdict := Visit (Id, Lodge, Hours, Within, Spare_Last);
   begin
      if V /= Scout then
         return V;
      elsif not Held (Feet, Within) then
         return Not_Held;
      elsif not In_Place (Feet, Lodge, Ranges.Centre (Id)) or else Nav.Kept_At (Feet.X, Feet.Y)
        or else Feet.Z < 0.0 or else Dry_Floor (Feet) /= Feet.Z
      then
         return No_Approach;
      end if;
      return Scout;
   end Recheck;

   procedure Observe
     (Id : Natural; Lodge, Origin : Vec3; Hours : Long_Float;
      Within : Castle.Nav.Region; Spare_Last : Natural;
      Result : out Watch; Way : out Castle.Nav.Route; Budget : Positive := 12_000;
      Weight : Float := Castle.Nav.Heuristic_Weight) is
      Centre : Vec3;
      --  Keep the three closest directions. Try one dry cell per
      --  direction, nearer or farther from the family as needed.
      Choices : array (1 .. 3) of Vec3;
      Count : Natural := 0;
      Spokes : constant := 16;
      function Middle (X : Float) return Float is ((Float (Cell (X)) + 0.5) * Nav.Cell_M);

      procedure Offer (P : Vec3) is
         D : constant Float := Distance_2 (P, Origin);
         J : Positive := Count + 1;
      begin
         while J > 1 and then D < Distance_2 (Choices (J - 1), Origin) loop
            if J <= Choices'Last then
               Choices (J) := Choices (J - 1);
            end if;
            J := J - 1;
         end loop;
         if J <= Choices'Last then
            Choices (J) := P;
            Count := Natural'Min (Choices'Last, Count + 1);
         end if;
      end Offer;

      procedure Look (Angle : Float) is
         Direction : constant Vec3 := (Cos (Angle), Sin (Angle), 0.0);
      begin
         for I in 0 .. 1 loop
            declare
               Q : Vec3 := Centre + Direction * (if I = 0 then H.Encounter_M - 2.0 else Quiet_M + 1.5);
            begin
               Q.X := Middle (Q.X);
               Q.Y := Middle (Q.Y);
               if In_Place (Q, Lodge, Centre) and then Held (Q, Within) and then not Nav.Kept_At (Q.X, Q.Y) then
                  Q.Z := Dry_Floor (Q);
                  if Q.Z >= 0.0 then
                     Offer (Q);
                     return;
                  end if;
               end if;
            end;
         end loop;
      end Look;
   begin
      Way := (others => <>);
      Result := (Status => Visit (Id, Lodge, Hours, Within, Spare_Last), others => <>);
      if Result.Status /= Scout then
         return;
      elsif not Held (Origin, Within) then
         Result.Status := Not_Held;
         return;
      end if;
      Centre := Ranges.Centre (Id);
      Result.Status := No_Approach;
      if Origin.Z not in 0.0 .. Float (Castle.Dims.Height_M)
        or else Distance_2 (Origin, Centre) < Quiet_M ** 2
        or else (Can_Check_Exit (Centre, Within) and then not H.Can_Walk_Off (Centre))
      then
         return;
      elsif In_Place (Origin, Lodge, Centre) and then not Nav.Kept_At (Origin.X, Origin.Y)
        and then Origin.Z >= 0.0 and then Dry_Floor (Origin) = Origin.Z
      then
         Offer (Origin);
      else
         declare
            Front : constant Float := Heading_Of (Origin - Centre, 0.0);
         begin
            for I in 0 .. Spokes - 1 loop
               Look (Front + Float (I) * (2.0 * Ada.Numerics.Pi / Float (Spokes)));
            end loop;
         end;
      end if;
      for J in 1 .. Count loop
         declare
            P : constant Vec3 := Choices (J);
            D : constant Vec3 := Normalize ((P.X - Centre.X, P.Y - Centre.Y, 0.0));
            --  Never take a shortcut across the grazing family. The
            --  temporary obstacle applies to path pulling as well.
            Quiet : constant Nav.Footprint := (Centre, D, Quiet_M, Quiet_M);
            Extra : constant Natural := Budget / 4;
            Limit : constant Natural := (if J = 1 then Budget - Extra * (Count - 1) else Extra);
         begin
            exit when Limit = 0;
            Way := Nav.Plan (Origin, P, Within => Within, Budget => Limit, Refuse => True,
                             Avoid => Quiet, Weight => Weight);
            if Exact (Way, Origin, P, Within) then
               Result := (Scout, P);
               return;
            end if;
         end;
      end loop;
      Way := (others => <>);
   end Observe;
end Castle.Hunting_Grounds;
