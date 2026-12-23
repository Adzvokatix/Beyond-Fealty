separate (Colony_Check)
procedure Square_Walk_Checks is
begin
   --  This fixture uses the same path and work rules as Set_Up.
   --  Set them here too when running just this group.
   Set_Path_Pull (False);
   Set_Path_Verge (False);
   Set_Build_Drawn (False);
   Set_Stable_Walls (False);
   Set_Bed_Free (False);
   --  a special zone's area is kept whole (John, 2026-11-21: "the area of a special zone like these
   --  takes precedent, so if a retaining wall is needed put it on the zones edge, shift the path. So
   --  the area of the campfire stays 11x11m + the wall on the sides if needed then the path that
   --  follows, the size can change overall")
   Put_Line ("the square's walls outside its floor, its path beyond them:");
   declare
      use Castle.Actions;
      R : Result;
      --  The meadow rising to the east from x = 30, a block every Rise_M metres (or, Diagonal, a block
      --  a metre to the north-east, as the older section's), the square eleven metres, its walls on.
      procedure Rising_Land (Rise_M : Float := 1.0; Sources : Boolean := False; Diagonal : Boolean := False;
                             Outside : Boolean := True; Corner : Boolean := False) is
      begin
         Reset;
         Set_Square_Wide (True);
         Set_Square_Walls (True);
         Set_Square_Outside (Outside);
         Set_Square_Stair_Corner (Corner);
         Set_Beds (False);
         Castle.Herds.Set_Scatter (True);
         Set_Labour (True);
         Set_Needs (False);
         Set_Skills (False);
         Set_Demand_Chain (False);
         Set_Box_Place (True);
         Set_Path_Level (True);
         Meadow;
         if Sources then                    --  (the boulder its stone is prised off)
            Set_Trees (Find'Unrestricted_Access, Shape'Unrestricted_Access);
            for T of Active loop
               Shape (T.I, T.J, Grow'Access);
            end loop;
            Porter_Ground;
         end if;
         if Diagonal then
            for Bx in 100 .. 250 loop
               for By in 60 .. 250 loop
                  declare
                     K : constant Integer :=
                       Integer (Float'Floor (Float (Bx + By - 236) * 0.25 / (Sqrt (2.0) * Rise_M)));
                  begin
                     for Z in 1 .. Integer'Min (K, 30) loop
                        Set (Bx, By, Ground_Row + Z - 1, (if Z = Integer'Min (K, 30) then Grass else Dirt));
                        if Z > 1 and then Get (Bx, By, Ground_Row + Z - 2) = Grass then
                           Set (Bx, By, Ground_Row + Z - 2, Dirt);
                        end if;
                     end loop;
                  end;
               end loop;
            end loop;
         else
            for K in 1 .. Integer (Float'Floor (33.0 / Rise_M)) loop
               Fill (30.0 + Rise_M * Float (K), 0.0, 64.0, 64.0, Ground_Row + K - 2, Ground_Row + K - 2, Dirt);
               Fill (30.0 + Rise_M * Float (K), 0.0, 64.0, 64.0, Ground_Row + K - 1, Ground_Row + K - 1, Grass);
            end loop;
         end if;
         Changed_World;
         Hours := 16.0 * 24.0;
         Set_Arrivals (6, 42);
      end Rising_Land;
      procedure Found (X, Y : Float; Way : Way_Index) is
      begin
         Perform ((What => Raise_Stake, By => The_Player, Stake_At => (X, Y, Ground_M), As_Square => True,
                   Stake_Way => Way), R);
         Index_All;
      end Found;
      function Top_B (Bx, By : Integer) return Integer is
      begin
         for Z in reverse 1 .. Ground_Row + 60 loop
            if Get (Bx, By, Z) not in Air | Tall_Grass then
               return Z;
            end if;
         end loop;
         return 0;
      end Top_B;
      --  the plan, kept by block column
      None : constant := Integer'First;
      type Col is record
         Top, Stone : Integer := None;
      end record;
      type Plan_Map is array (88 .. 216, 64 .. 192) of Col;
      Plan  : Plan_Map;
      Level : Integer := 0;
      procedure Note (Bx, By, Top, Stone, L : Integer) is
      begin
         Level := L;
         if Bx in Plan'Range (1) and then By in Plan'Range (2) then
            Plan (Bx, By) := (Top, Stone);
         end if;
      end Note;
      procedure Read_Plan is
      begin
         Plan := [others => [others => <>]];
         For_Wall_Plan (Note'Access);
      end Read_Plan;
      --  As built against as planned: columns of the plan whose top is not at its planned row, planned
      --  rows of stone that are not stone, blocks of stone that are in no column of the plan.  And of
      --  the floor, the zone's own columns: those not at its level, and those of stone, that no
      --  stair of its excuses (a stair is cut into the floor a metre wide squarely and 1.6 m aslant,
      --  and the earth beside its steps is faced with stone, a block column either side; nothing
      --  else of the floor is anything but floor).  A stair excuses its own place and no more: at
      --  the middle of its side, within Stair_M of that side's middle line, on that side of the
      --  square's middle; at an end of it, the corner of the floor End_M along the side and
      --  Deep_M in from it.  So that nothing stands at the middle of a side whose stair is in a corner.
      procedure Compare (Mx, My : Float; Aslant : Boolean; Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : out Natural) is
         Ex : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 1.0);
         Ey : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 0.0);
         Stair_M : constant Float := (if Aslant then 1.1 else 1.0);
         End_M   : constant Float := (if Aslant then 1.85 else 1.55);
         Deep_M  : constant Float := (if Aslant then 3.1 else 2.3);
         Half_M  : constant Float := 5.5;
         St : constant Stair_Places := Square_Walls_State.Stair_At;
         function Excused (U, V : Float) return Boolean is
         begin
            for Sd in 1 .. 4 loop
               declare
                  C : constant Float := (if Sd <= 2 then U else V) * (if Sd in 1 | 3 then 1.0 else -1.0);   --  out across the side
                  T : constant Float := (if Sd <= 2 then V else U);                                         --  along it
               begin
                  if (St (Sd) = At_Middle and then abs T <= Stair_M and then C > 0.0)
                    or else (St (Sd) = At_Low and then T < -Half_M + End_M and then C > Half_M - Deep_M)
                    or else (St (Sd) = At_High and then T > Half_M - End_M and then C > Half_M - Deep_M)
                  then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end Excused;
      begin
         Off := 0;
         Unlaid := 0;
         Stray := 0;
         Floor_Off := 0;
         Floor_Stone := 0;
         Strip_Stone := 0;
         for Bx in Plan'Range (1) loop
            for By in Plan'Range (2) loop
               if Plan (Bx, By).Top /= None then
                  if Top_B (Bx, By) /= Plan (Bx, By).Top then
                     Off := Off + 1;
                  end if;
                  --  (a column of a strip laid as path, where it stands over lower ground beside it, is
                  --  faced with stone under its top: its top stays path)
                  for Z in Plan (Bx, By).Stone .. Plan (Bx, By).Top loop
                     if Get (Bx, By, Z) /= Fieldstone and then not (Z = Plan (Bx, By).Top and then Get (Bx, By, Z) = Footpath) then
                        Unlaid := Unlaid + 1;
                     end if;
                  end loop;
               end if;
               declare
                  Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - Mx;
                  Dy : constant Float := (Float (By) + 0.5) * 0.25 - My;
                  U  : constant Float := Dx * Ex + Dy * Ey;
                  V  : constant Float := Dy * Ex - Dx * Ey;
                  Any_Stone : Boolean := False;
               begin
                  for Z in Ground_Row - 4 .. Ground_Row + 40 loop
                     if Get (Bx, By, Z) = Fieldstone then
                        Any_Stone := True;
                        if Plan (Bx, By).Top = None then
                           Stray := Stray + 1;
                        end if;
                     end if;
                  end loop;
                  if Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 1 then
                     if not Excused (U, V) then
                        if Top_B (Bx, By) /= Level then
                           Floor_Off := Floor_Off + 1;
                        end if;
                        if Any_Stone then
                           Floor_Stone := Floor_Stone + 1;
                        end if;
                     end if;
                  elsif Any_Stone then
                     Strip_Stone := Strip_Stone + 1;
                  end if;
               end;
            end loop;
         end loop;
      end Compare;
      function Pits_By (Mx, My : Float) return Natural is
         Pits : Natural := 0;
         X, Y : Float;
      begin
         X := Mx - 10.0;
         while X <= Mx + 10.0 loop
            Y := My - 10.0;
            while Y <= My + 10.0 loop
               declare
                  Z : constant Float := Castle.Nav.Surface_Z (X, Y);
               begin
                  if Z >= 0.0 and then Castle.Nav."=" (Castle.Nav.Plan (Stake, (X, Y, Z)).Result, Castle.Nav.Found)
                    and then not Castle.Nav."=" (Castle.Nav.Plan ((X, Y, Z), Stake).Result, Castle.Nav.Found)
                  then
                     Put_Line ("  no way back at" & X'Image & Y'Image & Z'Image & " at hour" & Hours'Image);
                     Pits := Pits + 1;
                  end if;
               end;
               Y := Y + 0.5;
            end loop;
            X := X + 0.5;
         end loop;
         return Pits;
      end Pits_By;
      function Strips_Img (S : Square_Strips) return String is
        (Img (S (1)) & " " & Img (S (2)) & " " & Img (S (3)) & " " & Img (S (4)));
      --  the sides of a ring of four corners, metres
      function Side_M (C : Lot_Corners; K : Positive) return Float is (Flat (C (K), C (K mod 4 + 1)));
   begin
      Check (not Square_Stair_Corner,
             "(a square's stair stands at the middle of its side as the game begins: Set_Square_Stair_Corner is off"
             & " until the colony is told otherwise)");
      --  squarely and aslant, on three rises: planned, founded, made on the spot
      for Try in 1 .. 3 loop
         declare
            Aslant : constant Boolean := Try = 3;
            Way    : constant Way_Index := (if Aslant then 1 else 0);
            Mx     : constant Float := (if Try = 1 then 36.0 else 38.0);
            My     : constant Float := 32.25;
         begin
            Rising_Land (Rise_M => (if Try = 1 then 2.0 else 1.0), Diagonal => Aslant);
            declare
               P : constant Square_Plan := Plan_Square ((Mx + 0.1, My - 0.05, Ground_M), Way);
               W0, W1 : Walls_View;
               Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
               Level_Was : Integer;
               Level_Path, Path_Out : Natural := 0;        --  (of the strips: columns laid as path, level with the floor)
               Plain : constant Float := (if Aslant then 12.02 else 12.0);
               Step  : constant Float := (if Aslant then 0.25 / Sqrt (2.0) else 0.25);
               --  (the sides of its path's ring, in Square_At's order: squarely south, east, north,
               --  west; aslant south-west, south-east, north-east, north-west; each as long as the
               --  plain ring's and a ring's width more for every ring kept at either end of it)
               Ends  : constant array (Boolean, 1 .. 4, 1 .. 2) of Positive :=
                 [False => [[2, 1], [4, 3], [1, 2], [3, 4]], True => [[3, 4], [2, 1], [4, 3], [1, 2]]];
               Ring_Ok : Boolean := True;
            begin
               Found (Mx + 0.1, My - 0.05, Way);
               Level_Was := Integer (Camp_State.Floor_Z * 4.0) - 1;
               for K in 1 .. 4 loop
                  Ring_Ok := Ring_Ok
                    and then abs (Side_M (P.Ring, K)
                                  - (Plain + Step * Float (P.Strip (Ends (Aslant, K, 1)) + P.Strip (Ends (Aslant, K, 2))))) < 0.02;
               end loop;
               Build_Camp_Now;
               Build_Paths_Now;
               W0 := Square_Walls_State;
               Read_Plan;
               Build_Walls_Now;
               Run (2);
               W1 := Square_Walls_State;
               Compare (Mx, My, Aslant, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
               --  (of the strips: what was laid as path with a quarter metre brought level)
               for Bx in Plan'Range (1) loop
                  for By in Plan'Range (2) loop
                     if Plan (Bx, By).Top /= None and then Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 0
                       and then Get (Bx, By, Top_B (Bx, By)) = Footpath
                     then
                        if Top_B (Bx, By) = Level then
                           Level_Path := Level_Path + 1;
                        else
                           Path_Out := Path_Out + 1;
                        end if;
                     end if;
                  end loop;
               end loop;
               Check (P.Ok and then R.Done and then Square_Is_Outside and then Square_Strips_Now = P.Strip
                      and then (for some S in 1 .. 4 => P.Strip (S) > 0) and then Ring_Ok
                      and then P.Level_Row = Level_Was and then Level_Was = Level,
                      (if Aslant then "aslant on ground rising a block a metre to the north-east"
                       elsif Try = 1 then "squarely on ground rising a block every two metres"
                       else "squarely on ground rising a block a metre")
                      & ": planned with rings kept along, against, left and right of its way " & Strips_Img (P.Strip)
                      & ", and founded so; its path's four lines " & Img (Side_M (P.Ring, 1), 2) & ", "
                      & Img (Side_M (P.Ring, 2), 2) & ", " & Img (Side_M (P.Ring, 3), 2) & " and "
                      & Img (Side_M (P.Ring, 4), 2) & " m; the level it was planned at is the level it is founded at");
               Check (W0.Outside and then W0.Strip = P.Strip and then W0.Need = P.Strip and then W0.Short = 0
                      and then W0.Unwalled = 0 and then W0.Unready = 0 and then W0.Stone_Left > 100,
                      "its path laid, it asks of each side the rings that were kept for it (" & Strips_Img (W0.Need)
                      & "): no wall stands steeper for want of one, no bank is left earth;" & W0.Stone_Left'Image
                      & " blocks of stone to lay," & W0.Lifts'Image & " lifts," & W0.Stairs'Image & " stairs");
               Check (W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0 and then Off = 0 and then Unlaid = 0
                      and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0 and then Strip_Stone > 40
                      and then Zone_At (1).Blocks = (if Aslant then 1_984 else 1_936)
                      and then Pits_By (Mx, My) = 0
                      and then Castle.Nav."=" (Castle.Nav.Plan ((20.0, 20.0, Ground_M), Stake).Result, Castle.Nav.Found),
                      "built: every column stands as planned (" & Img (Off) & " off, " & Img (Unlaid) & " rows unlaid, "
                      & Img (Stray) & " blocks of stone astray); **all of its floor is floor**: of its"
                      & Zone_At (1).Blocks'Image & " block columns none but a stair's is off its level (" & Img (Floor_Off)
                      & ") or stone (" & Img (Floor_Stone) & "); " & Img (Strip_Stone)
                      & " columns of stone stand outside it; no spot by it is a pit, and the fire is got to from the meadow");
               if Try = 1 then
                  Check (Level_Path > 20 and then Path_Out = 0,
                         "where its path lies level with its floor the strip between them is laid level with both, as"
                         & " path: " & Img (Level_Path) & " block columns of it (none of them off the floor's level)");
               end if;
               declare
                  Data : constant Bytes := Save;
                  Ok   : Boolean;
               begin
                  Set_Square_Outside (False);
                  Load (Data, Ok);
                  Check (Ok and then Save = Data and then Square_Is_Outside and then Square_Strips_Now = P.Strip
                         and then Square_Walls_State = W1,
                         "saved, and loaded where squares are founded with their walls inside: the same bytes, its"
                         & " strips its own still, nothing more to lay");
                  Set_Square_Outside (True);
               end;
            end;
         end;
      end loop;
      --  a square's stair in a corner of the zone, not at the middle of its side: **the rule kept
      --  behind its switch, off** (Set_Square_Stair_Corner, --square-stair-corner).  It was built on
      --  his "The path level at one corner is great, move the stair to the opposite corner instead of
      --  the center, if a stair is to be had it's to be at the corner of the zone", read as a
      --  square's; he meant the stockyard's (John, 2026-11-21, evening: "No let's go back to square
      --  stair middle, I was talking about the stockyard having the stair in the corner rather than
      --  the middle").  These are its checks, each with the switch on.
      declare
         --  The way between the path before the stair that side Sd has at Spot and the fire, there and
         --  back, in metres (under 0: none): from the middle of that side's path, moved along the side
         --  to before the stair (where the walking map has no floor there, a quarter metre further in).
         function Stair_Way (Aslant : Boolean; Sd : Positive; Spot : Stair_Spot) return Float is
            Ex  : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 1.0);
            Ey  : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 0.0);
            Mid : constant Vec3 := Square_Path_Middle (Sd);
            Ax  : constant Float := (if Sd <= 2 then -Ey else Ex);          --  (along the side)
            Ay  : constant Float := (if Sd <= 2 then Ex else Ey);
            function Length (Rt : Castle.Nav.Route) return Float is
               D : Float := 0.0;
            begin
               for K in 2 .. Rt.N loop
                  D := D + Flat (Rt.Pts (K).P, Rt.Pts (K - 1).P);
               end loop;
               return D;
            end Length;
         begin
            for Try in 0 .. 6 loop
               declare
                  T : constant Float := (if Spot = At_High then 1.0 else -1.0) * (4.9 - 0.25 * Float (Try));
                  X : constant Float := Mid.X + T * Ax;
                  Y : constant Float := Mid.Y + T * Ay;
                  Z : constant Float := Castle.Nav.Surface_Z (X, Y);
               begin
                  if Z >= 0.0 then
                     declare
                        To_Fire : constant Castle.Nav.Route := Castle.Nav.Plan ((X, Y, Z), Stake);
                        Back    : constant Castle.Nav.Route := Castle.Nav.Plan (Stake, (X, Y, Z));
                     begin
                        return (if Castle.Nav."=" (To_Fire.Result, Castle.Nav.Found)
                                  and then Castle.Nav."=" (Back.Result, Castle.Nav.Found)
                                then Length (To_Fire) + Length (Back) else -1.0);
                     end;
                  end if;
               end;
            end loop;
            return -2.0;
         end Stair_Way;
         --  What stands by a corner of the floor, 3 m each way of it and all the path and strip
         --  outside: every block column's top and what it is made of.
         type Corner_Look is array (-12 .. 11, -12 .. 11) of Integer;
         function Look (Cx, Cy, Sx, Sy : Integer) return Corner_Look is
            L : Corner_Look;
         begin
            for A in L'Range (1) loop
               for C in L'Range (2) loop
                  declare
                     Bx : constant Integer := Cx - Sx * A;       --  (A, C: block columns in from the corner; under 0: outside)
                     By : constant Integer := Cy - Sy * C;
                     T  : constant Integer := Top_B (Bx, By);
                  begin
                     L (A, C) := T * 64 + Material'Pos (Get (Bx, By, T));
                  end;
               end loop;
            end loop;
            return L;
         end Look;
      begin
         --  squarely, a bank even along its east side and one under its west: a stair at an end of each,
         --  in corners diagonally across; its middle on an even block corner north, and an odd one
         for Try in 1 .. 2 loop
            Rising_Land (Corner => True);
            Found (38.1, (if Try = 1 then 32.2 else 32.45), 0);
            declare
               My : constant Float := (if Try = 1 then 32.25 else 32.5);
               X0 : constant Integer := B (38.0 + 0.01);
               Y0 : constant Integer := B (My + 0.01);
               Wide : constant Integer := (if (Y0 + 22) mod 2 = 0 then 4 else 5);
               W0, W1 : Walls_View;
               Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
               --  (the columns of the floor off its level: east of its middle and west, the rows they are in)
               E_Lo, W_Lo : Integer := Integer'Last;
               E_Hi, W_Hi : Integer := Integer'First;
               E_N, W_N : Natural := 0;
               Steps_Ok : Boolean := True;
               East_M, West_M : Float;
            begin
               Build_Camp_Now;
               Build_Paths_Now;
               W0 := Square_Walls_State;
               Read_Plan;
               Build_Walls_Now;
               Run (2);
               W1 := Square_Walls_State;
               Compare (38.0, My, False, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
               for Bx in X0 - 22 .. X0 + 21 loop
                  for By in Y0 - 22 .. Y0 + 21 loop
                     if Plan (Bx, By).Top /= None and then Plan (Bx, By).Top /= Level then
                        if Bx >= X0 then
                           E_Lo := Integer'Min (E_Lo, By);
                           E_Hi := Integer'Max (E_Hi, By);
                           E_N := E_N + 1;
                           --  (a block a step: each column a block under the one outside it, of stone)
                           Steps_Ok := Steps_Ok
                             and then Plan (Bx, By).Top = (if Bx = X0 + 21 then Top_B (X0 + 22, By) else Plan (Bx + 1, By).Top) - 1
                             and then Get (Bx, By, Plan (Bx, By).Top) = Fieldstone;
                        else
                           W_Lo := Integer'Min (W_Lo, By);
                           W_Hi := Integer'Max (W_Hi, By);
                           W_N := W_N + 1;
                           Steps_Ok := Steps_Ok
                             and then Plan (Bx, By).Top = (if Bx = X0 - 22 then Top_B (X0 - 23, By) else Plan (Bx - 1, By).Top) + 1
                             and then Get (Bx, By, Plan (Bx, By).Top) = Fieldstone;
                        end if;
                     end if;
                  end loop;
               end loop;
               East_M := Stair_Way (False, 1, At_Low);
               West_M := Stair_Way (False, 2, At_High);
               Check (R.Done and then W0.Stairs = 2 and then W0.Stair_At = [At_Low, At_High, No_Stair, No_Stair]
                      and then W0.Stairs_Lost = 0 and then W0.Stairs_Shared = 0 and then W0.Too_High = 0
                      and then E_N > 0 and then W_N > 0
                      and then E_Lo = Y0 - 22 and then E_Hi = Y0 - 23 + Wide and then (E_Hi - 3) mod 2 = 0
                      and then W_Hi = Y0 + 21 and then W_Lo = Y0 + 22 - Wide and then W_Lo mod 2 = 0
                      and then Steps_Ok
                      and then Plan (X0 + 21, Y0).Top = Level and then Plan (X0 - 22, Y0).Top = Level,
                      "squarely, a bank even along its east side and one under its west"
                      & (if Try = 1 then "" else ", its middle a block north") & ": a stair at an end of each, the east"
                      & " side's in the south-east corner and the west side's in the north-west, diagonally across; "
                      & Img (Wide) & " block columns wide from the floor's corner (rows " & Img (E_Lo - (Y0 - 22)) & " to "
                      & Img (E_Hi - (Y0 - 22)) & " of its 44 east, " & Img (W_Lo - (Y0 - 22)) & " to " & Img (W_Hi - (Y0 - 22))
                      & " west), its inner four two whole cells of the walking map, a block a step (" & Img (E_N) & " and "
                      & Img (W_N) & " columns off the floor's level), its treads of stone; nothing at the middle of"
                      & " either side");
               Check (W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0 and then Off = 0 and then Unlaid = 0
                      and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0 and then Pits_By (38.0, My) = 0
                      and then East_M in 10.0 .. 24.0 and then West_M in 10.0 .. 24.0,
                      "built: every column as planned (" & Img (Off) & " off, " & Img (Unlaid) & " rows unlaid, " & Img (Stray)
                      & " astray), none of the floor but the two corners off its level or stone (" & Img (Floor_Off) & ", "
                      & Img (Floor_Stone) & "), no pit; from the path before each stair to the fire and back "
                      & Img (East_M, 1) & " and " & Img (West_M, 1) & " m");
            end;
         end loop;
         --  squarely on ground rising to the north-east: the path comes in level at the north-west and
         --  south-east corners, and every side is banked at its middle.  With the stair at the middle,
         --  four; in a corner, the east side's and the north side's are one stair in the north-east
         --  corner, the west's and the south's one in the south-west.  And what he praised is the
         --  measure: by the two level corners every block is what it is with the stairs at the middles.
         declare
            X0 : constant Integer := B (38.0 + 0.01);
            Y0 : constant Integer := B (32.25 + 0.01);
            type Looks is array (Boolean, 1 .. 2) of Corner_Look;
            L  : Looks;
            W  : array (Boolean) of Walls_View;
            St : array (Boolean) of Stair_Sites;
            Left : array (Boolean) of Natural := [others => 1];
            Pits : array (Boolean) of Natural := [others => 1];
            Differ : Natural := 0;
            Ne_M, Sw_M : Float := -9.0;
         begin
            for Corner in Boolean loop
               Rising_Land (Rise_M => 1.3, Diagonal => True, Corner => Corner);
               Found (38.1, 32.2, 0);
               Build_Camp_Now;
               Build_Paths_Now;
               W (Corner) := Square_Walls_State;
               St (Corner) := Square_Stair_Sites;
               Build_Walls_Now;
               Run (2);
               Left (Corner) := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left + Square_Walls_State.Inside;
               Pits (Corner) := Pits_By (38.0, 32.25);
               L (Corner, 1) := Look (X0 - 22, Y0 + 21, -1, 1);       --  (the north-west corner of the floor)
               L (Corner, 2) := Look (X0 + 21, Y0 - 22, 1, -1);       --  (the south-east)
               if Corner then
                  Ne_M := Stair_Way (False, 3, At_High);
                  Sw_M := Stair_Way (False, 4, At_Low);
               end if;
            end loop;
            for K in 1 .. 2 loop
               for A in Corner_Look'Range (1) loop
                  for C in Corner_Look'Range (2) loop
                     if L (True, K) (A, C) /= L (False, K) (A, C) then
                        Differ := Differ + 1;
                     end if;
                  end loop;
               end loop;
            end loop;
            Check (R.Done and then W (False).Stairs = 4
                   and then W (False).Stair_At = [At_Middle, At_Middle, At_Middle, At_Middle]
                   and then W (True).Stairs = 2 and then W (True).Stair_At = [No_Stair, No_Stair, At_High, At_Low]
                   and then W (True).Stairs_Shared = 2 and then W (True).Stairs_Lost = 0
                   and then (St (True) (2, At_High).Level or else St (True) (3, At_Low).Level)
                   and then (St (True) (1, At_Low).Level or else St (True) (4, At_High).Level)
                   and then St (True) (1, At_High).Takes and then St (True) (3, At_High).Takes
                   and then St (True) (2, At_Low).Takes and then St (True) (4, At_Low).Takes
                   and then not St (True) (1, At_Low).Takes and then not St (True) (3, At_Low).Takes
                   and then Left (True) = 0 and then Left (False) = 0 and then Pits (True) = 0 and then Pits (False) = 0
                   and then Ne_M in 10.0 .. 26.0 and then Sw_M in 10.0 .. 26.0,
                   "squarely on ground rising to the north-east, its path level at the north-west and south-east"
                   & " corners: with the stair at the middle of its side (Set_Square_Stair_Corner off) four, one a"
                   & " side; in the corner each side's stair is at the end away from its level end, the opposite"
                   & " corner, the east and north sides' one stair in the north-east corner (a bank of"
                   & St (True) (3, At_High).Least_B'Image & " to" & St (True) (3, At_High).Most_B'Image
                   & " blocks) and the west and south sides' one in the south-west (" & Img (W (True).Stairs_Shared)
                   & " sides' stairs another side's); built whole, no pit; from the path before them to the fire and"
                   & " back " & Img (Ne_M, 1) & " and " & Img (Sw_M, 1) & " m");
            Check (Differ = 0,
                   "what he praised is the measure: within 3 m of the two level corners, and over their strips and"
                   & " paths, every block column stands as high and of the same stuff with the stairs in the corners"
                   & " as with the stairs at the middles (" & Img (Differ) & " of 1,152 differ)");
         end;
         --  a corner that is a level way in on one side only.  On the flat, the ground west of the
         --  square raised, and its south side's path left level to the corner: the west side is
         --  banked from end to end and the south side comes in level where they meet.  First with
         --  both ends of the west side taking a stair (three blocks at the south end, five at the
         --  north, where the north side's path is raised too): it stands at the north end, the
         --  opposite corner from the level one, though the bank is higher there.  Then with the
         --  ground at the north end raised a block only (the path there is brought level with the
         --  floor: no bank at all, as the check's own line prints): it stands at the south end all
         --  the same, beside the level way in, and is counted.
         for Try in 1 .. 2 loop
            Rising_Land (Rise_M => 100.0, Corner => True);
            if Try = 1 then
               Fill (26.0, 20.0, 32.5, 32.25, Ground_Row, Ground_Row + 2, Dirt);
               Fill (26.0, 32.25, 32.5, 44.0, Ground_Row, Ground_Row + 4, Dirt);
               Fill (32.5, 37.75, 35.0, 44.0, Ground_Row, Ground_Row + 4, Dirt);
            else
               Fill (26.0, 20.0, 32.5, 35.75, Ground_Row, Ground_Row + 2, Dirt);
               Fill (26.0, 35.75, 32.5, 44.0, Ground_Row, Ground_Row + 1, Dirt);
            end if;
            Changed_World;
            Found (38.1, 32.2, 0);
            declare
               W0, W1 : Walls_View;
               St : Stair_Sites;
               Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
               Way : Float;
            begin
               Build_Camp_Now;
               Build_Paths_Now;
               W0 := Square_Walls_State;
               St := Square_Stair_Sites;
               Read_Plan;
               Build_Walls_Now;
               Run (2);
               W1 := Square_Walls_State;
               Compare (38.0, 32.25, False, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
               Way := Stair_Way (False, 2, (if Try = 1 then At_High else At_Low));
               Check (R.Done and then St (2, At_Low).Takes and then St (2, At_Middle).Takes
                      and then St (2, At_High).Takes = (Try = 1)
                      and then St (4, At_Low).Level and then St (3, At_Low).Level = (Try = 2)
                      and then (Try = 2 or else St (2, At_Low).Most_B < St (2, At_High).Most_B)
                      and then W0.Stairs = 1
                      and then W0.Stair_At = [No_Stair, (if Try = 1 then At_High else At_Low), No_Stair, No_Stair]
                      and then W0.Stairs_By_Level = (if Try = 1 then 0 else 1) and then W0.Stairs_Lost = 0
                      and then W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0 and then Off = 0
                      and then Unlaid = 0 and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0
                      and then Pits_By (38.0, 32.25) = 0 and then Way in 10.0 .. 30.0,
                      (if Try = 1
                       then "a side banked from end to end (" & Img (St (2, At_Low).Most_B) & " blocks at one end, "
                            & Img (St (2, At_High).Most_B) & " at the other, both taking a stair), the next side's path"
                            & " level where they meet at its lower end: the stair stands at the far end from that"
                            & " corner, against the higher bank, not beside the level way in"
                       else "a side with one end only that takes a stair (" & Img (St (2, At_Low).Most_B) & " blocks; "
                            & Img (St (2, At_High).Most_B) & " at the other), the next side's path level where they meet"
                            & " there: the stair stands at that end all the same, beside the level way in, and is"
                            & " counted (" & Img (W0.Stairs_By_Level) & ")")
                      & "; built whole, none of the floor off its level or stone but the stair's corner, no pit; from"
                      & " the path before it to the fire and back " & Img (Way, 1) & " m");
            end;
         end loop;
         --  aslant, a bank even along its north-east side and one under its south-west
         Rising_Land (Diagonal => True, Corner => True);
         Found (38.1, 32.2, 1);
         declare
            W0, W1 : Walls_View;
            Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
            Up_M, Down_M : Float;
         begin
            Build_Camp_Now;
            Build_Paths_Now;
            W0 := Square_Walls_State;
            Read_Plan;
            Build_Walls_Now;
            Run (2);
            W1 := Square_Walls_State;
            Compare (38.0, 32.25, True, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
            Up_M := Stair_Way (True, 1, At_Low);
            Down_M := Stair_Way (True, 2, At_High);
            Check (R.Done and then W0.Stairs = 2 and then W0.Stair_At = [At_Low, At_High, No_Stair, No_Stair]
                   and then W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0 and then Off = 0
                   and then Unlaid = 0 and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0
                   and then Pits_By (38.0, 32.25) = 0 and then Up_M in 10.0 .. 26.0 and then Down_M in 10.0 .. 26.0,
                   "aslant, a bank even along its north-east side and one under its south-west: the first side's stair"
                   & " in the floor's east corner and the other's in its west, diagonally across; built, every column"
                   & " as planned, none of the floor but those two corners off its level or stone (" & Img (Floor_Off)
                   & ", " & Img (Floor_Stone) & "), no pit; from the path before each to the fire and back "
                   & Img (Up_M, 1) & " and " & Img (Down_M, 1) & " m");
         end;
         --  a square with its walls on its own edge keeps its stair at the middle: the wall of the side
         --  it would meet in a corner stands on the floor's outermost columns there
         Rising_Land (Outside => False, Corner => True);
         Found (38.1, 32.2, 0);
         Build_Camp_Now;
         Build_Paths_Now;
         Check (Square_Stair_Corner and then not Square_Is_Outside
                and then Square_Walls_State.Stair_At = [At_Middle, At_Middle, No_Stair, No_Stair],
                "(a square founded with its walls on its own edge, --square-walls-inside, keeps its stair at the"
                & " middle of its side, as squares were)");
      end;
      --  aslant, a strip is two rings or none: a path at 45 degrees that a stockpile or a turned house
      --  can lie along runs on every other diagonal of the block grid.  (With a ring a lift, two sides
      --  that met with strips an odd number apart had lines that crossed at the middle of a block's
      --  edge; a stockpile held by such a side was refused, "it overlaps a path", or put down along a
      --  path of its own 18 cm beside the square's.  Found 2026-11-21 at four of seven angled squares
      --  with a strip, by the band that starved for want of its stockpile.)
      declare
         Found_One : Boolean := False;
         Tried, Odd : Natural := 0;
         Rises  : constant array (1 .. 4) of Float := [2.0, 1.5, 3.0, 1.0];
         Places : constant array (1 .. 5) of Float := [34.0, 36.0, 38.0, 40.0, 33.0];
      begin
         for Rise of Rises loop
            for Mx of Places loop
               Rising_Land (Rise_M => Rise);
               declare
                  P : constant Square_Plan := Plan_Square ((Mx + 0.1, 32.2, Ground_M), 1);
               begin
                  if P.Ok then
                     Tried := Tried + 1;
                     if (for some S in 1 .. 4 => P.Strip (S) not in 0 | 2) then
                        Odd := Odd + 1;
                     end if;
                  end if;
                  --  (the first with a strip on one side and none on the next: founded, a stockpile held
                  --  by each side)
                  if P.Ok and then not Found_One
                    and then (P.Strip (1) /= P.Strip (3) or else P.Strip (3) /= P.Strip (2) or else P.Strip (2) /= P.Strip (4))
                  then
                     Found_One := True;
                     Found (Mx + 0.1, 32.2, 1);
                     Build_Camp_Now;
                     Build_Paths_Now;
                     declare
                        On_Corners, Along : Natural := 0;
                        --  (held eight and a half metres east or west and north or south of its middle, its
                        --  path's way that side's: north-east, north-west, south-west, south-east)
                        Dx : constant array (1 .. 4) of Float := [1.0, -1.0, -1.0, 1.0];
                        Dy : constant array (1 .. 4) of Float := [1.0, 1.0, -1.0, -1.0];
                        Way : constant array (1 .. 4) of Way_Index := [7, 1, 3, 5];
                     begin
                        for K in 1 .. Path_Count loop
                           declare
                              A : constant Vec3 := Path_End (K, Second => False);
                              Z : constant Vec3 := Path_End (K, Second => True);
                           begin
                              if abs (A.X * 4.0 - Float'Rounding (A.X * 4.0)) < 0.001
                                and then abs (A.Y * 4.0 - Float'Rounding (A.Y * 4.0)) < 0.001
                                and then abs (Z.X * 4.0 - Float'Rounding (Z.X * 4.0)) < 0.001
                                and then abs (Z.Y * 4.0 - Float'Rounding (Z.Y * 4.0)) < 0.001
                              then
                                 On_Corners := On_Corners + 1;
                              end if;
                           end;
                        end loop;
                        for D in 1 .. 4 loop
                           declare
                              B : constant Box_Plan :=
                                Plan_Box (Stockpile_Box, (Mx + 8.5 * Dx (D), 32.25 + 8.5 * Dy (D), Ground_M), Way (D));
                           begin
                              if B.Where.Snap in Along_Path | At_End and then B.New_Path_M < 0.01 then
                                 Along := Along + 1;
                              end if;
                           end;
                        end loop;
                        Check (R.Done and then Path_Count = 4 and then On_Corners = 4 and then Along = 4
                               and then Square_Walls_State.Unready = 0,
                               "aslant, rings kept " & Strips_Img (P.Strip) & ": each of the four stretches of its path"
                               & " begins and ends on a corner of blocks (" & Img (On_Corners) & "), and a stockpile held"
                               & " by each side lies along that side's own path, none of its path new (" & Img (Along)
                               & " of four)");
                     end;
                  end if;
               end;
            end loop;
         end loop;
         Check (Found_One and then Tried >= 8 and then Odd = 0,
                "of " & Img (Tried) & " angled squares planned on four rises every strip is two rings or none ("
                & Img (Odd) & " with any other)");
      end;
      --  housing pulled along a walled side: the strip is nobody's to zone (pulled with a row toward the
      --  square it took the strip, eighty block columns of it along ten metres; the strip was then not
      --  laid as path where it should be and the wall stood on housing)
      declare
         Zoned, Housing : array (Pull_Rows) of Natural := [others => 0];
         Left_After : Natural := 0;
      begin
         for Rows in Pull_Rows loop
            Rising_Land (Rise_M => 2.0);
            Found (36.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            --  (along its north side's path, which lies a ring further out: a strip between it and the floor)
            Perform ((What => Pull_Housing, By => The_Player, Begun => (32.0, 38.5, Ground_M),
                      Pulled_To => (40.0, 38.5, Ground_M), Rows => Rows), R);
            Build_Walls_Now;
            Zoned (Rows) := Square_Walls_State.Strip_Zoned;
            Left_After := Left_After + Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
            for Z in 1 .. Zone_Count loop
               if Zone_At (Z).Kind = Habitation_Zone then
                  Housing (Rows) := Housing (Rows) + Zone_At (Z).Blocks;
               end if;
            end loop;
         end loop;
         Check (Square_Strips_Now (3) = 1 and then (for all Rows in Pull_Rows => Zoned (Rows) = 0)
                and then Housing (Both_Sides) > 200
                and then (Housing (Side_Begun) = 0) /= (Housing (Other_Side) = 0)
                and then Housing (Both_Sides) = Natural'Max (Housing (Side_Begun), Housing (Other_Side))
                and then Left_After = 0,
                "housing pulled along a walled side, a row this side, the other, and both: no block column of the"
                & " strip is taken (" & Img (Zoned (Side_Begun)) & ", " & Img (Zoned (Other_Side)) & ", "
                & Img (Zoned (Both_Sides)) & "); the row away from the square is zoned (" & Img (Housing (Both_Sides))
                & " block columns), the row toward it has no ground, as beside a floor; the walls are built whole");
      end;
      --  a square founded with its walls inside keeps them there: saved, loaded under the rule
      Rising_Land (Outside => False);
      Found (38.1, 32.2, 0);
      declare
         P : constant Boolean := not Square_Is_Outside and then Square_Strips_Now = [0, 0, 0, 0];
         W0 : Walls_View;
         Ok : Boolean;
      begin
         Build_Camp_Now;
         Build_Paths_Now;
         W0 := Square_Walls_State;
         declare
            Data : constant Bytes := Save;
         begin
            Set_Square_Outside (True);
            Load (Data, Ok);
            Check (P and then Ok and then Save = Data and then not Square_Is_Outside and then Square_Walls_State = W0
                   and then not W0.Outside and then W0.Columns > 100,
                   "(with Set_Square_Outside off, --square-walls-inside: founded with its walls on its own edge,"
                   & W0.Columns'Image & " block columns of its floor wall, ledge or stair; saved, and loaded under the"
                   & " rule: the same bytes and the same plan: a square keeps the rule it was founded under)");
         end;
      end;
      --  the path as laid asks more than was kept: a bank raised beside a square founded on level
      --  ground (no strip on any side), and one raised higher beside a side with one ring kept
      for Try in 1 .. 2 loop
         Rising_Land (Rise_M => (if Try = 1 then 40.0 else 2.0));
         Found ((if Try = 1 then 20.1 else 36.1), 32.2, 0);
         declare
            Mx : constant Float := (if Try = 1 then 20.0 else 36.0);
            Kept : constant Square_Strips := Square_Strips_Now;
            W0, W1 : Walls_View;
            Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
         begin
            --  (east of it, from its floor's edge out: the ground raised)
            Fill (Mx + 5.5, 26.0, Mx + 9.0, 38.5, Ground_Row, Ground_Row + (if Try = 1 then 2 else 9), Dirt);
            Changed_World;
            Build_Camp_Now;
            Build_Paths_Now;
            W0 := Square_Walls_State;
            Read_Plan;
            Build_Walls_Now;
            Run (2);
            W1 := Square_Walls_State;
            Compare (Mx, 32.25, False, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
            if Try = 1 then
               Check (R.Done and then Kept = [0, 0, 0, 0] and then W0.Need (1) >= 1 and then W0.Unwalled > 20
                      and then W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0
                      and then Floor_Off = 0 and then Floor_Stone = 0 and then Pits_By (Mx, 32.25) = 0,
                      "a bank raised beside a square founded with no strip on that side: its path as laid asks"
                      & W0.Need (1)'Image & " ring; the bank is left earth along" & W0.Unwalled'Image
                      & " block columns of the floor's edge, nothing is counted as left to lay, and none of the floor"
                      & " is taken for it (" & Img (Floor_Off) & " off its level, " & Img (Floor_Stone) & " stone)");
            else
               Check (R.Done and then Kept (1) in 1 .. 2 and then W0.Need (1) > Kept (1) and then W0.Short > 20
                      and then W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Inside = 0 and then Off = 0
                      and then Unlaid = 0 and then Floor_Off = 0 and then Floor_Stone = 0 and then Pits_By (Mx, 32.25) = 0,
                      "a bank raised higher beside a side with" & Kept (1)'Image & " ring kept: its path as laid asks"
                      & W0.Need (1)'Image & "; the wall stands steeper in the rings it has (" & Img (W0.Short)
                      & " block columns of it take more than a lift), every column as planned, none of the floor taken,"
                      & " no pit");
            end if;
         end;
      end loop;
      --  the band builds them
      for Way in 0 .. 1 loop
         Rising_Land (Sources => True, Diagonal => Way = 1);
         Found (38.1, 32.2, Way);
         declare
            W0, W1 : Walls_View;
            Done_At, No_Way, In_Wall, Pits, Wall_Hands_Most : Natural := 0;
            Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
            Saved_Ok : Boolean := True;
            Halfway  : Boolean := False;
         begin
            Build_Camp_Now;
            Build_Paths_Now;
            Stoke (400.0);                             --  (its fire lit: the walls wait for that)
            Run (1);
            W0 := Square_Walls_State;
            Read_Plan;
            for S in 1 .. 14_000 loop
               Run (1);
               declare
                  Hands : Natural := 0;
               begin
                  for I in 1 .. Members loop
                     declare
                        W : constant Vec3 := Where (I);
                     begin
                        if not Castle.Nav."=" (Castle.Nav.Plan (W, Stake).Result, Castle.Nav.Found) then
                           No_Way := No_Way + 1;
                        end if;
                        if Get (B (W.X), B (W.Y), B (W.Z + 0.05) + 2) = Fieldstone
                          or else Get (B (W.X), B (W.Y), B (W.Z + 0.05) + 3) = Fieldstone
                        then
                           In_Wall := In_Wall + 1;
                        end if;
                        if Ada.Strings.Fixed.Index (Status (I), "the square's wall") > 0 then
                           Hands := Hands + 1;
                        end if;
                     end;
                  end loop;
                  Wall_Hands_Most := Natural'Max (Wall_Hands_Most, Hands);
               end;
               if S mod 20 = 0 then
                  Pits := Pits + Pits_By (38.0, 32.25);
               end if;
               if not Halfway and then Walls_Left in 1 .. W0.Stone_Left / 2 then
                  Halfway := True;
                  declare
                     Data : constant Bytes := Save;
                     Left : constant Natural := Walls_Left;
                     Ok   : Boolean;
                  begin
                     Load (Data, Ok);
                     Saved_Ok := Ok and then Save = Data;
                     Run (1);
                     Saved_Ok := Saved_Ok and then Walls_Left <= Left and then Walls_Left + 4 * Wall_Per_Stone >= Left;
                  end;
               end if;
               if Square_Walls_State.Stone_Left = 0 and then Square_Walls_State.Dig_Left = 0 then
                  Done_At := S;
                  exit;
               end if;
            end loop;
            Run (30);
            W1 := Square_Walls_State;
            Compare (38.0, 32.25, Way = 1, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
            Check (R.Done and then W0.Outside and then W0.Stone_Left > 200 and then Done_At > 0 and then No_Way = 0
                   and then In_Wall = 0 and then Pits = 0 and then W1.Stone_Left = 0 and then Off = 0 and then Unlaid = 0
                   and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0 and then W1.Inside = 0
                   and then Halfway and then Saved_Ok and then Wall_Hands_Most in 1 .. 6
                   and then (for all I in 1 .. Members => Carried (I) = 0),
                   (if Way = 0 then "squarely" else "aslant") & ", built by the band:" & W0.Stone_Left'Image
                   & " blocks of stone laid in" & Done_At'Image & " colony seconds (" & Img (Wall_Hands_Most)
                   & " at it at the most); at every second each of the six has a way to the fire (" & Img (No_Way)
                   & " without) and none stands in a wall (" & Img (In_Wall) & "); every twenty seconds no spot by it is a pit ("
                   & Img (Pits) & "); half laid, it is saved and loaded to the same bytes and goes on; at the end"
                   & " every column stands as planned (" & Img (Off) & " off, " & Img (Unlaid) & " rows unlaid, "
                   & Img (Stray) & " blocks of stone astray), all of its floor is floor, and nobody is left holding stone");
         end;
      end loop;

      --  A square with a tree on it is planned at the level it is founded at.  (Found by the gate's
      --  debug scan of real places, 2026-11-21: the founding's level, Choose_Level's, counts the
      --  ground under a tree's foot, two blocks down under its roots, among what is to be filled;
      --  the plan's did not.  So three squares of 320 on seed 1 were founded a block lower than the
      --  level their strips had been judged against, and one of them had a side with no strip kept
      --  where a wall was wanted.)  On the flat, three trees on the floor, the south of the floor
      --  two blocks lower over a column more each time: the level drops a block at some size, and
      --  at every size the plan says the level the square is then founded at.  (With the plan's
      --  level reckoned without the trees' feet it fails at the three sizes from the drop on.)
      declare
         Tried, Same, High, Low, First_Low : Natural := 0;
      begin
         for Hollow in 470 .. 495 loop
            Rising_Land (Rise_M => 100.0);            --  (no rise within the meadow: flat)
            for N in 0 .. Hollow - 1 loop             --  (the floor is block columns 106 .. 149 each way)
               Set (106 + N mod 44, 106 + N / 44, Ground_Row - 1, Air);       --  (the meadow's top row)
               Set (106 + N mod 44, 106 + N / 44, Ground_Row - 2, Air);
               Set (106 + N mod 44, 106 + N / 44, Ground_Row - 3, Grass);
            end loop;
            for Z in Ground_Row - 2 .. Ground_Row + 12 loop        --  (trunks, rooted as a tree's is)
               Set (128, 142, Z, Log);
               Set (136, 138, Z, Log);
               Set (120, 138, Z, Log);
            end loop;
            Changed_World;
            declare
               Pl : constant Square_Plan := Plan_Square ((32.0, 32.0, Ground_M), 0);
               Founded_Row : Integer;
            begin
               Found (32.0, 32.0, 0);
               Founded_Row := Integer (Float'Rounding (Camp_State.Floor_Z * 4.0)) - 1;
               Tried := Tried + 1;
               if Pl.Ok and then R.Done and then Pl.Level_Row = Founded_Row then
                  Same := Same + 1;
               end if;
               if Founded_Row = Ground_Row - 1 then
                  High := High + 1;
               elsif Founded_Row = Ground_Row - 2 then
                  Low := Low + 1;
                  if First_Low = 0 then
                     First_Low := Hollow;
                  end if;
               end if;
            end;
         end loop;
         Check (Same = Tried and then High > 0 and then Low > 0 and then High + Low = Tried,
                "three trees on its floor, the south of the floor two blocks lower: at each of" & Tried'Image
                & " sizes of the lower part the plan says the level it is founded at (" & Img (Same)
                & "); within them the level drops a block (" & Img (High) & " at the meadow's," & Low'Image
                & " a block lower, from" & First_Low'Image & " columns)");
      end;

      --  A square whose middle lies under a tree is founded on the ground its plan read (found 2026-11-21,
      --  measuring the stockyard against 323 real squares).  The plan's middle has the height of the
      --  highest floor there, a bough of the crown; the stake was asked for near that height.  A sheet
      --  of timber five metres over the middle of the meadow, as a crown's boughs lie: over the fire's
      --  own block column (the stake's place was put on it, and the band arrived up there with it), and
      --  over all of the middle's cell but that column (no ground was found within four metres, and
      --  the square its plan had shown as taken was refused).
      for Case_N in 1 .. 2 loop
         for On in reverse Boolean loop
            Rising_Land (Rise_M => 100.0);
            Set_Fire_Ground (On);
            Fill (28.5, 28.5, 35.5, 35.5, Ground_Row + 19, Ground_Row + 19, Log);
            if Case_N = 2 then
               Set (128, 128, Ground_Row + 19, Air);
            end if;
            Changed_World;
            declare
               Pl   : constant Square_Plan := Plan_Square ((32.0, 32.0, Ground_M), 0);
               High : Natural := 0;
            begin
               Found (32.0, 32.0, 0);
               if R.Done then
                  for I in 1 .. Members loop
                     if Where (I).Z > Ground_M + 1.0 then
                        High := High + 1;
                     end if;
                  end loop;
               end if;
               if On then
                  Check (Pl.Ok and then R.Done and then abs (Stake.Z - Ground_M) < 0.01 and then High = 0
                         and then Members = 6,
                         (if Case_N = 1 then "a bough five metres over its fire's own place"
                          else "a bough over the middle but not over the fire's own block column")
                         & ": planned, and founded on the ground under it (the stake's place "
                         & Img (Stake.Z - Ground_M, 2) & " m over the meadow), the band on the ground round it ("
                         & Img (High) & " of them over a metre up)");
               elsif Case_N = 1 then
                  Check (Pl.Ok and then R.Done and then Stake.Z > Ground_M + 4.0 and then High > 0,
                         "(with Set_Fire_Ground off, --no-fire-ground, as it was: the stake's place is on the bough, "
                         & Img (Stake.Z - Ground_M, 2) & " m up, and " & Img (High) & " of the band arrive up there)");
               else
                  Check (Pl.Ok and then not R.Done,
                         "(with it off, as it was: the plan says yes and the founding refuses, '"
                         & Why_Not ((What => Raise_Stake, By => The_Player, Stake_At => (32.0, 32.0, Ground_M),
                                     As_Square => True, Stake_Way => 0), R) & "')");
               end if;
            end;
         end loop;
      end loop;
      Set_Fire_Ground (True);

      --  and a tree whose foot stands on the fire's own block column (it is felled before anything is
      --  made there): the stake's place is the ground beside its foot, not its top and not the ground
      --  under its roots
      for On in reverse Boolean loop
         Rising_Land (Rise_M => 100.0);
         Set_Fire_Ground (On);
         for Z in Ground_Row - 2 .. Ground_Row + 12 loop        --  (a trunk, rooted as a tree's is)
            Set (128, 128, Z, Log);
         end loop;
         Changed_World;
         declare
            Pl : constant Square_Plan := Plan_Square ((32.0, 32.0, Ground_M), 0);
         begin
            Found (32.0, 32.0, 0);
            if On then
               Check (Pl.Ok and then R.Done and then abs (Stake.Z - Ground_M) < 0.01
                      and then (for all I in 1 .. Members => Where (I).Z < Ground_M + 1.0),
                      "a tree's foot on its fire's own place: planned, and founded on the ground beside the foot (the"
                      & " stake's place " & Img (Stake.Z - Ground_M, 2) & " m over the meadow)");
            else
               Check (Pl.Ok and then (not R.Done or else abs (Stake.Z - Ground_M) > 0.4),
                      "(with Set_Fire_Ground off, as it was: "
                      & (if R.Done then "the stake's place " & Img (Stake.Z - Ground_M, 2) & " m off the meadow's level)"
                         else "refused after its plan said yes)"));
            end if;
         end;
      end loop;
      Set_Fire_Ground (True);

      --  The square's path stepped with stone (John, 2026-11-21: "we need to do something about having
      --  the .5m jumps in the path around the square too"; of the ways put to him, 2026-11-22: "Steps
      --  of stone", and "The only thing left to fix on the square is the path jumps").
      Put_Line ("the square's path stepped with stone:");
      declare
         --  How its path steps, as it stands (For_Square_Path_Slices): quarter metres read and those
         --  at the floor's level; steps of two blocks or more from one to the next, and those of them
         --  where a level one meets one that is not; quarter metres with a tread of stone, those of
         --  them not all stone at one row, and their columns of stone.
         type Path_Read is record
            Slices, Level, Jumps, At_End, Stone_Sl, Stone_Part, Stone_Cols : Natural := 0;
         end record;
         function Read_Path return Path_Read is
            None : constant := Integer'First;
            type Row is array (0 .. 127) of Integer;
            Mid, Lo, Hi : array (1 .. 4) of Row := [others => [others => None]];
            Pr : Path_Read;
            procedure Note
              (Side : Positive; Slice, Slices : Natural; Columns : Positive; Lowest, Middle, Highest : Integer; Stone : Natural)
            is
               pragma Unreferenced (Slices);
            begin
               Mid (Side) (Slice) := Middle;
               Lo (Side) (Slice) := Lowest;
               Hi (Side) (Slice) := Highest;
               Pr.Slices := Pr.Slices + 1;
               if Lowest = 0 and then Highest = 0 then
                  Pr.Level := Pr.Level + 1;
               end if;
               if Stone > 0 then
                  Pr.Stone_Sl := Pr.Stone_Sl + 1;
                  Pr.Stone_Cols := Pr.Stone_Cols + Stone;
                  if Stone < Columns or else Lowest /= Highest then
                     Pr.Stone_Part := Pr.Stone_Part + 1;
                  end if;
               end if;
            end Note;
         begin
            For_Square_Path_Slices (Note'Access);
            for Sd in 1 .. 4 loop
               for K in 0 .. 126 loop
                  if Mid (Sd) (K) /= None and then Mid (Sd) (K + 1) /= None
                    and then abs (Mid (Sd) (K + 1) - Mid (Sd) (K)) >= 2
                  then
                     Pr.Jumps := Pr.Jumps + 1;
                     if (Lo (Sd) (K) = 0 and then Hi (Sd) (K) = 0) /= (Lo (Sd) (K + 1) = 0 and then Hi (Sd) (K + 1) = 0) then
                        Pr.At_End := Pr.At_End + 1;
                     end if;
                  end if;
               end loop;
            end loop;
            return Pr;
         end Read_Path;
         --  The ground by the square as it stands: every block column's top and what it is of.
         type World is array (Plan'Range (1), Plan'Range (2)) of Integer;
         type World_Access is access World;
         procedure Look (W : World_Access) is
         begin
            for Bx in W'Range (1) loop
               for By in W'Range (2) loop
                  W (Bx, By) := Top_B (Bx, By) * 64 + Material'Pos (Get (Bx, By, Top_B (Bx, By)));
               end loop;
            end loop;
         end Look;
         function Differ (A, C : World_Access) return Natural is
            N : Natural := 0;
         begin
            for Bx in A'Range (1) loop
               for By in A'Range (2) loop
                  if A (Bx, By) /= C (Bx, By) then
                     N := N + 1;
                  end if;
               end loop;
            end loop;
            return N;
         end Differ;
         Stone_Pos : constant Integer := Material'Pos (Fieldstone);
         Path_Pos  : constant Integer := Material'Pos (Footpath);
         W_Off, W_On, W_Bouts, W_Mixed, W_Back : constant World_Access := new World;
      begin
         --  squarely and aslant on ground rising a block a metre: with the steps off the path stands
         --  two or three blocks off the level stretch's end at once; with them on it goes there a block
         --  a quarter metre, every tread of stone; the levelled stretch, the stairs and everything
         --  but the steps and the strips beside them are what they were
         for Try in 1 .. 2 loop
            declare
               Aslant : constant Boolean := Try = 2;
               Way    : constant Way_Index := (if Aslant then 1 else 0);
               Mx     : constant Float := 38.0;
               My     : constant Float := 32.25;
               Pr     : array (Boolean) of Path_Read;
               W0, W1 : array (Boolean) of Walls_View;
               Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural := 99;
               Pits   : array (Boolean) of Natural := [others => 99];
               Treads, Changed, Far, Floor_Changed, Paved_Level, Moved_Level : Natural := 0;
            begin
               for Steps in Boolean loop
                  Rising_Land (Rise_M => 1.0, Diagonal => Aslant);
                  Set_Path_Steps (Steps);
                  Found (Mx + 0.1, My - 0.05, Way);
                  Build_Camp_Now;
                  Build_Paths_Now;
                  W0 (Steps) := Square_Walls_State;
                  Read_Plan;
                  Build_Walls_Now;
                  Run (2);
                  W1 (Steps) := Square_Walls_State;
                  Pr (Steps) := Read_Path;
                  Pits (Steps) := Pits_By (Mx, My);
                  if Steps then
                     Compare (Mx, My, Aslant, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
                     Look (W_On);
                  else
                     Look (W_Off);
                  end if;
               end loop;
               --  A landing receives stone at the original level. Check its elevation
               --  separately from its material and keep the square floor untouched.
               for Bx in World'Range (1) loop
                  for By in World'Range (2) loop
                     if W_Off (Bx, By) mod 64 = Path_Pos then
                        if W_On (Bx, By) mod 64 = Stone_Pos then
                           Treads := Treads + 1;
                           if W_Off (Bx, By) / 64 = Level then
                              Paved_Level := Paved_Level + 1;
                           end if;
                        end if;
                        if W_Off (Bx, By) / 64 = Level and then W_On (Bx, By) / 64 /= Level then
                           Moved_Level := Moved_Level + 1;
                        end if;
                     end if;
                  end loop;
               end loop;
               for Bx in World'Range (1) loop
                  for By in World'Range (2) loop
                     if W_On (Bx, By) /= W_Off (Bx, By) then
                        Changed := Changed + 1;
                        if Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 1 then
                           Floor_Changed := Floor_Changed + 1;
                        end if;
                        if not (for some Dx in -2 .. 2 =>
                                  Bx + Dx in World'Range (1)
                                  and then (for some Dy in -2 .. 2 =>
                                              By + Dy in World'Range (2)
                                              and then W_On (Bx + Dx, By + Dy) mod 64 = Stone_Pos
                                              and then W_Off (Bx + Dx, By + Dy) mod 64 = Path_Pos))
                        then
                           Far := Far + 1;
                        end if;
                     end if;
                  end loop;
               end loop;
               Check (R.Done and then Pr (False).At_End >= 2 and then Pr (False).Stone_Sl = 0
                      and then W0 (False).Path_Steps = 0 and then W1 (False).Stone_Left = 0,
                      (if Aslant then "aslant" else "squarely") & " on ground rising a block a metre, with the steps off"
                      & " (--no-path-steps), as it was: of " & Img (Pr (False).Slices) & " quarter metres of its path "
                      & Img (Pr (False).Level) & " lie at the floor's level, and the path stands two blocks or more off the"
                      & " next quarter metre at " & Img (Pr (False).Jumps) & " places, " & Img (Pr (False).At_End)
                      & " of them where a levelled stretch ends");
               Check (W0 (True).Path_Steps > 0 and then W0 (True).Step_Slices > 0
                      and then W1 (True).Stone_Left = 0 and then W1 (True).Dig_Left = 0 and then W1 (True).Path_Steps = 0
                      and then Pr (True).At_End = 0 and then Pr (True).Jumps <= Pr (False).Jumps - Pr (False).At_End
                      and then Pr (True).Level = Pr (False).Level and then Pr (True).Slices = Pr (False).Slices
                      and then Pr (True).Stone_Sl = W0 (True).Step_Slices and then Pr (True).Stone_Part = 0
                      and then Pr (True).Stone_Cols = W0 (True).Path_Steps and then Treads = Pr (True).Stone_Cols,
                      "with them on: " & Img (W0 (True).Step_Slices) & " quarter metres are planned as steps ("
                      & Img (W0 (True).Path_Steps) & " block columns), and built: the path stands two blocks or more off"
                      & " the next quarter metre at " & Img (Pr (True).Jumps) & " places, " & Img (Pr (True).At_End)
                      & " of them where a levelled stretch ends; every step all of stone at one row ("
                      & Img (Pr (True).Stone_Sl) & " quarter metres, " & Img (Pr (True).Stone_Cols) & " treads); as many"
                      & " quarter metres at the floor's level as before (" & Img (Pr (True).Level) & ")");
               Check (Off = 0 and then Unlaid = 0 and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0
                      and then Pits (True) = 0 and then Pits (False) = 0
                      and then W0 (True).Stairs = W0 (False).Stairs and then W0 (True).Stair_At = W0 (False).Stair_At
                      and then W1 (True).Stair_At = W0 (False).Stair_At and then W1 (False).Stair_At = W0 (False).Stair_At
                      and then Floor_Changed = 0 and then Moved_Level = 0 and then Far = 0 and then Changed >= Treads
                      and then Paved_Level = (if Aslant then 12 else 16),
                      "built as planned (" & Img (Off) & " off, " & Img (Unlaid) & " rows unlaid, " & Img (Stray)
                      & " astray), no pit; **the stairs stand where they stood** (" & Img (W0 (True).Stairs) & " of them),"
                      & " no column of the floor differs from the square without the steps (" & Img (Floor_Changed)
                      & "), " & Img (Paved_Level) & " columns paved at grade and " & Img (Moved_Level) & " moved. Of "
                      & Img (Changed) & " block columns that differ, " & Img (Treads) & " are treads and " & Img (Far)
                      & " lie further than two block columns from one (the strips beside the steps go by them)");
            end;
         end loop;
         --  no stair is made by the steps: the middle of a side, where its stair stands or would, is
         --  left as the path lies.  (Whether a side has a stair is read from the path before its
         --  middle metre: a bank of three blocks or more all across.  On the north side here the path
         --  stands three blocks over the floor from a metre west of the middle on, but for one block
         --  column before the middle that stands two: no stair.  A flight from the levelled stretch's
         --  end reaches that quarter metre as its third; brought to one row, three, it made the bank
         --  three all across, and a stair was planned at the middle of a side that had none, after the
         --  steps were laid, with nothing counted as done: found at two of 323 real squares by
         --  tools/square_sites.sh, whose walls then never came to an end.)
         declare
            W0, W1 : Walls_View;
            Pr : Path_Read;
            Mx : constant Float := 38.0;
            My : constant Float := 32.25;
         begin
            Rising_Land (Rise_M => 100.0);
            Set_Path_Steps (True);
            for Bx in B (Mx - 1.0) .. B (Mx + 4.0) - 1 loop          --  (five metres of it, from a metre west of the middle)
               for By in B (My + 5.5) .. B (My + 20.0) loop
                  for Z in Ground_Row - 1 .. Ground_Row + 1 loop
                     Set (Bx, By, Z, Dirt);
                  end loop;
                  Set (Bx, By, Ground_Row + 2, Grass);
               end loop;
            end loop;
            Set (B (Mx - 0.5), B (My + 5.75), Ground_Row + 2, Air);          --  (one column a block lower, before the middle)
            Set (B (Mx - 0.5), B (My + 5.75), Ground_Row + 1, Grass);
            Changed_World;
            Found (Mx + 0.1, My - 0.05, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            W0 := Square_Walls_State;
            Build_Walls_Now;
            Run (2);
            W1 := Square_Walls_State;
            Pr := Read_Path;
            Check (R.Done and then Square_Strips_Now (3) = 1 and then W0.Stairs = 0 and then W0.Step_Slices = 7
                   and then W1.Stairs = 0 and then W1.Stone_Left = 0 and then W1.Dig_Left = 0 and then W1.Path_Steps = 0
                   and then Pr.Stone_Sl = W0.Step_Slices and then Pr.Stone_Part = 0 and then Pr.At_End = 0
                   and then Get (B (Mx - 0.5), B (My + 5.75), Ground_Row + 1) = Footpath
                   and then Get (B (Mx - 0.5), B (My + 5.75), Ground_Row + 2) = Air,
                   "both flights reach the bank with " & Img (Pr.Stone_Sl)
                   & " paved slices. The low spot stays open and no new stair appears");
         end;
         --  the same whoever builds what first: the walls and steps laid a stone at a time; the paths
         --  laid last metre first; and the walls built when half the paths are laid, then the rest
         declare
            Pr_B, Pr_M, Pr_K : Path_Read;
            Left_B, Left_M : Natural := 99;
            D_Bouts, D_Mixed, D_Mixed_Off, D_Back, D_Back_Off : Natural := 0;
            N : Natural := 0;
         begin
            --  (W_On holds the aslant square from the loop above: the square made squarely again, at once)
            Rising_Land (Rise_M => 1.0);
            Set_Path_Steps (True);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            Build_Walls_Now;
            Run (2);
            Look (W_On);
            Rising_Land (Rise_M => 1.0);
            Set_Path_Steps (True);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            while N < 20_000 and then (Square_Walls_State.Stone_Left > 0 or else Square_Walls_State.Dig_Left > 0) loop
               Build_Walls_Now (Most => 1);
               N := N + 1;
            end loop;
            Run (2);
            Left_B := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
            Pr_B := Read_Path;
            Look (W_Bouts);
            D_Bouts := Differ (W_On, W_Bouts);
            --  half the paths, the walls, the rest, the walls
            Rising_Land (Rise_M => 1.0);
            Set_Path_Steps (True);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now (Most => 26);
            Build_Walls_Now;
            Build_Paths_Now;
            Build_Walls_Now;
            Run (2);
            Left_M := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
            Pr_M := Read_Path;
            Look (W_Mixed);
            D_Mixed := Differ (W_On, W_Mixed);
            --  the paths laid backward (and the same with the steps off, for what the path itself does)
            Rising_Land (Rise_M => 1.0);
            Set_Path_Steps (True);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now (Backward => True);
            Build_Walls_Now;
            Run (2);
            Pr_K := Read_Path;
            Look (W_Back);
            D_Back := Differ (W_On, W_Back);
            Rising_Land (Rise_M => 1.0);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now (Backward => True);
            Build_Walls_Now;
            Run (2);
            Look (W_Back);
            Rising_Land (Rise_M => 1.0);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            Build_Walls_Now;
            Run (2);
            Look (W_Off);
            D_Back_Off := Differ (W_Off, W_Back);
            --  (and half the paths, the walls, the rest, with the steps off: what building a wall before
            --  its corner's other path is laid does by itself)
            Rising_Land (Rise_M => 1.0);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now (Most => 26);
            Build_Walls_Now;
            Build_Paths_Now;
            Build_Walls_Now;
            Run (2);
            Look (W_Back);
            D_Mixed_Off := Differ (W_Off, W_Back);
            Check (Left_B = 0 and then D_Bouts = 0 and then Pr_B.At_End = 0 and then N > 50,
                   "laid a stone at a time (" & Img (N) & " bouts: a step is dug only with the stone for its tread in"
                   & " hand), the square stands as it does built at once: " & Img (D_Bouts) & " block columns differ");
            Check (Left_M = 0 and then D_Mixed = D_Mixed_Off and then Pr_M.At_End = 0,
                   "its walls built when half its path is laid, then the rest of the path and the rest of the walls: "
                   & Img (D_Mixed) & " block columns differ from the square whose path was all laid first, as many as"
                   & " with the steps off (" & Img (D_Mixed_Off) & ": a strip's corner walled by one side's path before"
                   & " the other's is laid; the steps add nothing to it); no step of two blocks or more at a levelled"
                   & " stretch's end (" & Img (Pr_M.At_End) & ")");
            Check (D_Back = D_Back_Off and then Pr_K.At_End = 0,
                   "its path laid last metre first: " & Img (D_Back) & " block columns differ from the square laid first"
                   & " metre first, as many as with the steps off (" & Img (D_Back_Off) & ": the steps add nothing to what"
                   & " the order of laying does to the path itself)");
         end;
         --  **a strip's column waits for the path it is planned against** (2026-11-22, later;
         --  Set_Strip_Wait): the walls built when half the path's metres are laid, then the rest of
         --  the path and the rest of the walls, against the square whose path was all laid first.  A
         --  column of two sides' strips was walled by the side whose path was laid, and a column
         --  beside a quarter metre that later became a step was capped a block over it; nothing
         --  takes laid stone up.  Waiting, the square stands the same either way; and built in
         --  order it is the square it was.
         declare
            D, Left : array (Boolean) of Natural := [others => 99];
            D_Order : Natural := 99;
         begin
            for Wait in Boolean loop
               Rising_Land (Rise_M => 1.0);
               Set_Path_Steps (True);
               Set_Strip_Wait (Wait);
               Found (38.1, 32.2, 0);
               Build_Camp_Now;
               Build_Paths_Now;
               Build_Walls_Now;
               Run (2);
               Look (if Wait then W_On else W_Off);
               Rising_Land (Rise_M => 1.0);
               Set_Path_Steps (True);
               Set_Strip_Wait (Wait);
               Found (38.1, 32.2, 0);
               Build_Camp_Now;
               Build_Paths_Now (Most => 26);
               Build_Walls_Now;
               Build_Paths_Now;
               Build_Walls_Now;
               Run (2);
               Left (Wait) := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
               Look (W_Mixed);
               D (Wait) := Differ ((if Wait then W_On else W_Off), W_Mixed);
            end loop;
            D_Order := Differ (W_On, W_Off);
            Check (R.Done and then D (False) > 0 and then D (True) = 0 and then D_Order = 0
                   and then Left (True) = 0 and then Left (False) = 0,
                   "its walls built when half its path is laid, then the rest of the path and the rest of the walls: with"
                   & " a strip's column walled as soon as one path beside it is laid (--no-strip-wait) " & Img (D (False))
                   & " block columns differ from the square whose path was all laid first; **waiting for the path it is"
                   & " planned against, none** (" & Img (D (True)) & "); nothing of the walls is left to lay either way, and"
                   & " built in order the square is the square it was (" & Img (D_Order) & " block columns differ)");
         end;
         Set_Strip_Wait (False);
         --  one standing on a quarter metre of path that is cut down to a step: on the step when the
         --  bout is done (the laying has its guard, one who stands where a block goes; the digging
         --  takes the ground from under whoever stands on it)
         declare
            Sx, Sy : Integer := 0;
            Was, Planned : Integer := 0;
            W : Vec3;
         begin
            Rising_Land (Rise_M => 1.0);
            Set_Path_Steps (True);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            Run (1);
            Read_Plan;
            for Bx in Plan'Range (1) loop
               for By in Plan'Range (2) loop
                  if Sx = 0 and then Plan (Bx, By).Top /= None and then Get (Bx, By, Top_B (Bx, By)) = Footpath
                    and then Top_B (Bx, By) >= Plan (Bx, By).Top + 2
                    and then Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 0
                  then
                     Sx := Bx;
                     Sy := By;
                     Was := Top_B (Bx, By);
                     Planned := Plan (Bx, By).Top;
                  end if;
               end loop;
            end loop;
            Hold_Still (1, ((Float (Sx) + 0.5) * 0.25, (Float (Sy) + 0.5) * 0.25, Float (Was + 1) * 0.25), 600.0);
            Build_Walls_Now;
            W := Where (1);
            Check (Sx > 0 and then Was - Planned = 2 and then Top_B (Sx, Sy) = Planned
                   and then Get (Sx, Sy, Planned) = Fieldstone and then B (W.X) = Sx and then B (W.Y) = Sy
                   and then abs (W.Z - Float (Planned + 1) * 0.25) < 0.01
                   and then Castle.Nav."=" (Castle.Nav.Plan (W, Stake).Result, Castle.Nav.Found),
                   "one standing on a quarter metre of path that is cut two blocks down to a step stands on the step"
                   & " when the bout is done (" & Img (W.Z - Float (Planned + 1) * 0.25, 2) & " m over its tread), and has"
                   & " its way to the fire");
         end;
         --  the band builds them, with the walls: stone prised off the boulder, a load at a time
         --  (and again with the corners laid as one and stepped, 2026-11-22, later: the landings in
         --  the square metres where two sides' paths cross are built by the band with the rest)
         for Corners in Boolean loop
         declare
            W0, W1 : Walls_View;
            Pr : Path_Read;
            Done_At, No_Way, In_Wall, Pits : Natural := 0;
            Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural;
            Saved_Ok : Boolean := True;
            Halfway  : Boolean := False;
            Steps_0  : Natural := 0;
            Far_Steps : Natural := 0;     --  (steps' columns 6.5 m or more east or north of the fire)
            Landings, Part_Landings, Corner_Treads : Natural := 0;
            W_Now : constant World_Access := new World;
         begin
            --  (rising a block every metre and a third to the north-east: banks, and strips, on all four
            --  sides; the north and the east sides' paths lie past 6.5 m from the fire)
            if Corners then
               --  (level ground, the land beyond the floor's north-east corner three blocks higher: the east
               --  and the north sides' levelled stretches run up to a corner that is not level, which is
               --  made a landing a block up)
               Rising_Land (Rise_M => 100.0, Sources => True);
               Fill (Pond_X0 - 0.25, Pond_Y0 - 0.25, Pond_X1 + 0.25, Pond_Y1 + 0.25, Ground_Row - 1, Ground_Row - 1, Grass);
               for Bx in B (38.0 + 5.5) .. B (38.0 + 9.0) loop     --  (the pond, which lies under this square, filled)
                  for By in B (32.25 + 5.5) .. B (32.25 + 9.0) loop
                     for Z in Ground_Row - 1 .. Ground_Row + 1 loop
                        Set (Bx, By, Z, Dirt);
                     end loop;
                     Set (Bx, By, Ground_Row + 2, Grass);
                  end loop;
               end loop;
               Changed_World;
            else
               Rising_Land (Rise_M => 1.3, Sources => True, Diagonal => True);
            end if;
            Set_Path_Steps (True);
            Set_Corner_Whole (Corners);
            Set_Corner_Steps (Corners);
            Found (38.1, 32.2, 0);
            Build_Camp_Now;
            Build_Paths_Now;
            Stoke (400.0);                             --  (its fire lit: the walls wait for that)
            Run (1);
            W0 := Square_Walls_State;
            Steps_0 := W0.Path_Steps;
            Read_Plan;
            for Bx in Plan'Range (1) loop
               for By in Plan'Range (2) loop
                  if Plan (Bx, By).Top /= None and then Get (Bx, By, Top_B (Bx, By)) = Footpath
                    and then Top_B (Bx, By) /= Plan (Bx, By).Top
                    and then Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 0
                    and then Float'Max ((Float (Bx) + 0.5) * 0.25 - 38.0, (Float (By) + 0.5) * 0.25 - 32.25) >= 6.5
                  then
                     Far_Steps := Far_Steps + 1;
                  end if;
               end loop;
            end loop;
            for S in 1 .. 14_000 loop
               Run (1);
               for I in 1 .. Members loop
                  declare
                     W : constant Vec3 := Where (I);
                  begin
                     if not Castle.Nav."=" (Castle.Nav.Plan (W, Stake).Result, Castle.Nav.Found) then
                        No_Way := No_Way + 1;
                     end if;
                     if Get (B (W.X), B (W.Y), B (W.Z + 0.05) + 2) = Fieldstone
                       or else Get (B (W.X), B (W.Y), B (W.Z + 0.05) + 3) = Fieldstone
                     then
                        In_Wall := In_Wall + 1;
                     end if;
                  end;
               end loop;
               if S mod 20 = 0 then
                  Pits := Pits + Pits_By (38.0, 32.25);
               end if;
               --  (saved with some of its steps made and some not)
               if not Halfway and then Square_Walls_State.Path_Steps in 1 .. Steps_0 - 4 then
                  Halfway := True;
                  declare
                     Data : constant Bytes := Save;
                     Left : constant Natural := Square_Walls_State.Path_Steps;
                     Ok   : Boolean;
                  begin
                     Load (Data, Ok);
                     Saved_Ok := Ok and then Save = Data and then Square_Walls_State.Path_Steps = Left;
                  end;
               end if;
               if Square_Walls_State.Stone_Left = 0 and then Square_Walls_State.Dig_Left = 0 then
                  Done_At := S;
                  exit;
               end if;
            end loop;
            Run (30);
            W1 := Square_Walls_State;
            Pr := Read_Path;
            Compare (38.0, 32.25, False, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
            Look (W_Now);
            for Cn in 1 .. 4 loop
               declare
                  N, Stone_N : Natural := 0;
                  Lo : Integer := Integer'Last;
                  Hi : Integer := Integer'First;
               begin
                  for Bx in World'Range (1) loop
                     for By in World'Range (2) loop
                        if Square_Crossing (Bx, By) = Cn then
                           N := N + 1;
                           Lo := Integer'Min (Lo, W_Now (Bx, By) / 64);
                           Hi := Integer'Max (Hi, W_Now (Bx, By) / 64);
                           if W_Now (Bx, By) mod 64 = Stone_Pos then
                              Stone_N := Stone_N + 1;
                           end if;
                        end if;
                     end loop;
                  end loop;
                  Corner_Treads := Corner_Treads + Stone_N;
                  if Stone_N > 0 and then Stone_N = N and then Lo = Hi then
                     Landings := Landings + 1;
                  elsif Stone_N > 0 then
                     Part_Landings := Part_Landings + 1;
                  end if;
               end;
            end loop;
            --  (the tools' count of stone takes a column in the inner quarter of a corner for both its
            --  sides and one in the outer quarter for neither: with the corners stepped it is not the
            --  count of treads)
            Check (R.Done and then Steps_0 > 8 and then (Corners or else Far_Steps > 0) and then Done_At > 0 and then No_Way = 0
                   and then In_Wall = 0 and then Pits = 0 and then W1.Stone_Left = 0 and then W1.Path_Steps = 0
                   and then Pr.Stone_Sl = W0.Step_Slices and then (Corners or else Pr.Stone_Cols = Steps_0)
                   and then Pr.Stone_Part = 0
                   and then (if Corners then Landings >= 1 and then Part_Landings = 0 and then Pr.At_End = 0
                             else Corner_Treads = 0)
                   and then Off = 0 and then Unlaid = 0 and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0
                   and then (Corners or else Halfway) and then Saved_Ok
                   and then (for all I in 1 .. Members => Carried (I) = 0),
                   (if Corners then "with the corners laid as one and stepped, on level ground with the land beyond one"
                      & " corner three blocks higher (" & Img (Landings) & " of the corners a landing, "
                      & Img (Corner_Treads) & " treads in it, none partly made: " & Img (Part_Landings) & "): "
                    else "")
                   & "built by the band, with the walls" & (if Corners then "" else ", on ground rising to the north-east")
                   & ": its " & Img (Steps_0)
                   & " treads in " & Img (W0.Step_Slices) & " quarter metres laid (" & Img (Pr.Stone_Cols) & " of stone; "
                   & Img (Far_Steps) & " of them 6.5 m and more east or north of the fire, past the last square metre"
                   & " the camp's ground is counted in), all done in" & Done_At'Image & " colony seconds; at"
                   & " every second each of the six has a way to the fire (" & Img (No_Way) & " without) and none stands"
                   & " in stone (" & Img (In_Wall) & "); every twenty seconds no spot by it is a pit (" & Img (Pits)
                   & (if Corners then "); (a landing half made is saved in the corners' own check: here all of it is laid"
                        & " between two looks)"
                      else "); saved with some steps made and some not, it loads to the same bytes and the same steps still"
                        & " to make")
                   & "; at the end every column stands as planned, and nobody is left holding stone ("
                   & Img (Pr.At_End) & " steps of two blocks or more left at a levelled stretch's end"
                   & (if Corners then ")" else ": where two sides' paths cross)"));
         end;
         end loop;
         Set_Corner_Whole (False);
         Set_Corner_Steps (False);
         --  **the square metre where two sides' paths cross laid as one** (2026-11-22, later;
         --  Set_Corner_Whole): squarely and aslant on level ground with the land beyond one corner of
         --  the floor a block higher and one block column of that corner's square metre three blocks
         --  higher, the path laid first metre first and last metre first.  A quarter metre of each
         --  side's at a time, as it was, the columns beside that one were level or not by whichever
         --  side's metre reached them first; laid as one, it is the same square metre either way: all
         --  of it at the floor's level, or all of it as the land lay.
         for Try in 1 .. 2 loop
            declare
               Aslant : constant Boolean := Try = 2;
               Way    : constant Way_Index := (if Aslant then 1 else 0);
               Ex     : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 1.0);
               Ey     : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 0.0);
               W_Raw  : constant World_Access := new World;
               D      : array (Boolean) of Natural := [others => 0];
               Corners, Level_C, Land_C, Mixed_C, Unlaid : Natural := 0;
               Hump_X, Hump_Y : Integer := 0;
               Best   : Float := Float'Last;
               Left_High : Natural := 99;
               High_Top  : Material := Air;
               procedure Corner_Land (Hump : Boolean; High : Boolean := False) is
               begin
                  Rising_Land (Rise_M => 100.0);
                  for Bx in World'Range (1) loop
                     for By in World'Range (2) loop
                        declare
                           Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - 38.0;
                           Dy : constant Float := (Float (By) + 0.5) * 0.25 - 32.25;
                        begin
                           if Dx * Ex + Dy * Ey >= 5.5 and then Dy * Ex - Dx * Ey >= 5.5
                             and then Dx * Ex + Dy * Ey < 8.5 and then Dy * Ex - Dx * Ey < 8.5
                           then
                              --  (the meadow's top is the row under Ground_Row)
                              for Z in -1 .. (if High then 7 else -1) loop
                                 Set (Bx, By, Ground_Row + Z, Dirt);
                              end loop;
                              Set (Bx, By, Ground_Row + (if High then 8 else 0), Grass);
                           end if;
                        end;
                     end loop;
                  end loop;
                  if Hump and then not High then
                     Set (Hump_X, Hump_Y, Ground_Row, Dirt);
                     Set (Hump_X, Hump_Y, Ground_Row + 1, Dirt);
                     Set (Hump_X, Hump_Y, Ground_Row + 2, Grass);
                  end if;
                  Changed_World;
               end Corner_Land;
            begin
               --  (which block column: the one of that corner's square metre nearest the square's middle)
               Corner_Land (Hump => False);
               Set_Corner_Whole (True);
               Found (38.1, 32.2, Way);
               Build_Camp_Now;
               for Bx in World'Range (1) loop
                  for By in World'Range (2) loop
                     declare
                        Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - 38.0;
                        Dy : constant Float := (Float (By) + 0.5) * 0.25 - 32.25;
                     begin
                        if Square_Crossing (Bx, By) > 0 and then Dx * Ex + Dy * Ey > 0.0 and then Dy * Ex - Dx * Ey > 0.0
                          and then Dx * Dx + Dy * Dy < Best
                        then
                           Best := Dx * Dx + Dy * Dy;
                           Hump_X := Bx;
                           Hump_Y := By;
                        end if;
                     end;
                  end loop;
               end loop;
               for Whole in Boolean loop
                  for Back in Boolean loop
                     Corner_Land (Hump => True);
                     Set_Corner_Whole (Whole);
                     Look (W_Raw);
                     Found (38.1, 32.2, Way);
                     Build_Camp_Now;
                     Build_Paths_Now (Backward => Back);
                     Run (1);
                     Look (if Back then W_Back else W_On);
                     if Whole and then not Back then
                        Read_Plan;                             --  (for the floor's level)
                        for Cn in 1 .. 4 loop
                           declare
                              N, At_Level, As_Land : Natural := 0;
                           begin
                              for Bx in World'Range (1) loop
                                 for By in World'Range (2) loop
                                    if Square_Crossing (Bx, By) = Cn then
                                       N := N + 1;
                                       if W_On (Bx, By) mod 64 /= Path_Pos then
                                          Unlaid := Unlaid + 1;
                                       end if;
                                       if W_On (Bx, By) / 64 = Level then
                                          At_Level := At_Level + 1;
                                       end if;
                                       if W_On (Bx, By) / 64 = W_Raw (Bx, By) / 64 then
                                          As_Land := As_Land + 1;
                                       end if;
                                    end if;
                                 end loop;
                              end loop;
                              if N > 0 then
                                 Corners := Corners + 1;
                                 if At_Level = N then
                                    Level_C := Level_C + 1;
                                 elsif As_Land = N then
                                    Land_C := Land_C + 1;
                                 else
                                    Mixed_C := Mixed_C + 1;
                                 end if;
                              end if;
                           end;
                        end loop;
                     end if;
                  end loop;
                  D (Whole) := Differ (W_On, W_Back);
               end loop;
               --  (and all the land beyond that corner two and a quarter metres over the floor's level, a
               --  block out of the crossing's own reading and the last a stretch at the floor's level
               --  finds: it is laid where it lies, as its stretch finds it, and its metre is not left to lay.
               --  Passed over, the metre was counted again each second and somebody sent to it for ever:
               --  found by tools/square_sites.sh, whose square saved half built ran on to another state.)
               Corner_Land (Hump => True, High => True);
               Set_Corner_Whole (True);
               Found (38.1, 32.2, Way);
               Build_Camp_Now;
               Build_Paths_Now;
               Run (3);
               Left_High := Paths_To_Lay;
               High_Top := Get (Hump_X, Hump_Y, Top_B (Hump_X, Hump_Y));
               Check (R.Done and then Hump_X > 0 and then D (False) > 0 and then D (True) = 0 and then Corners = 4
                      and then Mixed_C = 0 and then Unlaid = 0 and then Level_C = 3 and then Land_C = 1
                      and then Left_High = 0 and then High_Top = Footpath,
                      "the square metre where two sides' paths cross, " & (if Aslant then "aslant" else "squarely")
                      & ", one block column of it three blocks over the floor's level and the rest one: laid a quarter"
                      & " metre of each side's at a time (--no-corner-whole) the square stands otherwise at "
                      & Img (D (False)) & " block columns with its path laid last metre first; **laid as one, at none** ("
                      & Img (D (True)) & "); of its four corners " & Img (Level_C) & " lie all at the floor's level and "
                      & Img (Land_C) & " all as the land lay, none partly (" & Img (Mixed_C) & "), every column of them"
                      & " path (" & Img (Unlaid) & " not); with the land beyond that corner two and a quarter metres up"
                      & " it is laid where it lies and no metre is left to lay (" & Img (Left_High) & ")");
            end;
         end loop;
         --  **the steps run into and through the corners** (2026-11-22, later; Set_Corner_Steps, with
         --  the corners laid as one): the square metre where two sides' paths cross is one step of a
         --  flight, a landing, and a flight that comes to it along one side goes on along the other.
         --  Squarely and aslant, on level ground with (1) the land beyond one corner of the floor
         --  three blocks higher: both sides' levelled stretches run up to a corner that is not
         --  level; (2) all the land beyond one side three blocks higher: the side before it runs
         --  level up to the corner, the side beyond lies three blocks up all along.
         for Try in 1 .. 4 loop
            declare
               Aslant : constant Boolean := Try mod 2 = 0;
               Side_Up : constant Boolean := Try > 2;
               Way    : constant Way_Index := (if Aslant then 1 else 0);
               Ex     : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 1.0);
               Ey     : constant Float := (if Aslant then 1.0 / Sqrt (2.0) else 0.0);
               Pr     : array (Boolean) of Path_Read;
               W0, W1 : array (Boolean) of Walls_View;
               Pits   : array (Boolean) of Natural := [others => 99];
               Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone : Natural := 99;
               Landings, Part_Landings, Floor_Changed, D_Back, D_Bouts, N_Bouts, Left_B : Natural := 0;
               Saved_Half, Saved_Ok : Boolean := False;
               W_Fwd  : constant World_Access := new World;
               procedure Corner_Land is
               begin
                  Rising_Land (Rise_M => 100.0);
                  for Bx in World'Range (1) loop
                     for By in World'Range (2) loop
                        declare
                           Dx : constant Float := (Float (Bx) + 0.5) * 0.25 - 38.0;
                           Dy : constant Float := (Float (By) + 0.5) * 0.25 - 32.25;
                           U  : constant Float := Dx * Ex + Dy * Ey;
                           V  : constant Float := Dy * Ex - Dx * Ey;
                        begin
                           if V >= 5.5 and then V < 12.0 and then abs U < 12.0 and then (Side_Up or else U >= 5.5) then
                              --  (the meadow's top is the row under Ground_Row)
                              for Z in Ground_Row - 1 .. Ground_Row + 1 loop
                                 Set (Bx, By, Z, Dirt);
                              end loop;
                              Set (Bx, By, Ground_Row + 2, Grass);
                           end if;
                        end;
                     end loop;
                  end loop;
                  Changed_World;
                  Set_Path_Steps (True);
                  Set_Corner_Whole (True);
               end Corner_Land;
            begin
               for Steps in Boolean loop
                  Corner_Land;
                  Set_Corner_Steps (Steps);
                  Found (38.1, 32.2, Way);
                  Build_Camp_Now;
                  Build_Paths_Now;
                  W0 (Steps) := Square_Walls_State;
                  Read_Plan;
                  Build_Walls_Now;
                  Run (2);
                  W1 (Steps) := Square_Walls_State;
                  Pr (Steps) := Read_Path;
                  Pits (Steps) := Pits_By (38.0, 32.25);
                  if Steps then
                     Compare (38.0, 32.25, Aslant, Off, Unlaid, Stray, Floor_Off, Floor_Stone, Strip_Stone);
                     Look (W_On);
                     for Cn in 1 .. 4 loop
                        declare
                           N, Stone_N : Natural := 0;
                           Lo : Integer := Integer'Last;
                           Hi : Integer := Integer'First;
                        begin
                           for Bx in World'Range (1) loop
                              for By in World'Range (2) loop
                                 if Square_Crossing (Bx, By) = Cn then
                                    N := N + 1;
                                    Lo := Integer'Min (Lo, W_On (Bx, By) / 64);
                                    Hi := Integer'Max (Hi, W_On (Bx, By) / 64);
                                    if W_On (Bx, By) mod 64 = Stone_Pos then
                                       Stone_N := Stone_N + 1;
                                    end if;
                                 end if;
                              end loop;
                           end loop;
                           if Stone_N > 0 and then Stone_N = N and then Lo = Hi then
                              Landings := Landings + 1;
                           elsif Stone_N > 0 then
                              Part_Landings := Part_Landings + 1;
                           end if;
                        end;
                     end loop;
                  else
                     Look (W_Off);
                  end if;
               end loop;
               for Bx in World'Range (1) loop
                  for By in World'Range (2) loop
                     if W_On (Bx, By) /= W_Off (Bx, By)
                       and then Zone_On ((Float (Bx) + 0.5) * 0.25, (Float (By) + 0.5) * 0.25) = 1
                     then
                        Floor_Changed := Floor_Changed + 1;
                     end if;
                  end loop;
               end loop;
               --  (laid last metre first, and a stone at a time: the same square)
               Corner_Land;
               Set_Corner_Steps (True);
               Found (38.1, 32.2, Way);
               Build_Camp_Now;
               Build_Paths_Now (Backward => True);
               Build_Walls_Now;
               Run (2);
               Look (W_Back);
               D_Back := Differ (W_On, W_Back);
               Corner_Land;
               Set_Corner_Steps (True);
               Found (38.1, 32.2, Way);
               Build_Camp_Now;
               Build_Paths_Now;
               while N_Bouts < 20_000 and then (Square_Walls_State.Stone_Left > 0 or else Square_Walls_State.Dig_Left > 0) loop
                  Build_Walls_Now (Most => 1);
                  N_Bouts := N_Bouts + 1;
                  --  (saved with a landing half made: it loads to the same bytes and the same steps still to make)
                  if not Saved_Half and then Square_Walls_State.Path_Steps > 0
                    and then (for some Bx in World'Range (1) =>
                                (for some By in World'Range (2) =>
                                   Square_Crossing (Bx, By) > 0 and then Get (Bx, By, Top_B (Bx, By)) = Fieldstone))
                    and then (for some Bx in World'Range (1) =>
                                (for some By in World'Range (2) =>
                                   Square_Crossing (Bx, By) > 0 and then Get (Bx, By, Top_B (Bx, By)) = Footpath
                                   and then Top_B (Bx, By) /= Level))
                  then
                     Saved_Half := True;
                     declare
                        Data : constant Bytes := Save;
                        Left : constant Natural := Square_Walls_State.Path_Steps;
                        Ok   : Boolean;
                     begin
                        Load (Data, Ok);
                        Saved_Ok := Ok and then Save = Data and then Square_Walls_State.Path_Steps = Left;
                     end;
                  end if;
               end loop;
               Run (2);
               Left_B := Square_Walls_State.Stone_Left + Square_Walls_State.Dig_Left;
               Look (W_Fwd);
               D_Bouts := Differ (W_On, W_Fwd);
               --  (beyond one corner: both levelled stretches end at the corner, two jumps at a levelled
               --  stretch's end, each said to be at a crossing; beyond one side: the side before it steps
               --  up a block beside the strip's end and stands two blocks under the corner)
               Check (R.Done and then Pr (False).Jumps >= 1 and then Pr (True).Jumps = 0 and then Pr (True).At_End = 0
                      and then (Side_Up or else (Pr (False).At_End >= 2 and then W0 (False).Steps_Barred (At_Crossing) >= 2))
                      and then Landings >= 1 and then Part_Landings = 0 and then Pr (True).Stone_Part = 0
                      and then Pr (True).Stone_Sl = W0 (True).Step_Slices and then W0 (True).Path_Steps > W0 (False).Path_Steps
                      and then W1 (True).Stone_Left = 0 and then W1 (True).Dig_Left = 0 and then W1 (True).Path_Steps = 0
                      and then W0 (True).Steps_Barred (At_Crossing) = 0,
                      (if Aslant then "aslant" else "squarely") & ", "
                      & (if Side_Up then "all the land beyond one side" else "the land beyond one corner of the floor")
                      & " three blocks higher: with no step where two sides' paths cross (--no-corner-steps) the path"
                      & " stands two blocks or more off the next quarter metre at " & Img (Pr (False).Jumps) & " places ("
                      & Img (Pr (False).At_End) & " of them a levelled stretch's end, "
                      & Img (W0 (False).Steps_Barred (At_Crossing)) & " said to be at a crossing); **with the steps run"
                      & " into the corners, at none** (" & Img (Pr (True).Jumps) & "): " & Img (Landings)
                      & " of the corners are landings, every column of stone at one row, none partly ("
                      & Img (Part_Landings) & "); " & Img (W0 (True).Path_Steps) & " treads planned for "
                      & Img (W0 (False).Path_Steps) & ", all laid");
               Check (Off = 0 and then Unlaid = 0 and then Stray = 0 and then Floor_Off = 0 and then Floor_Stone = 0
                      and then Pits (True) = 0 and then Pits (False) = 0 and then Floor_Changed = 0
                      and then W0 (True).Stairs = W0 (False).Stairs and then W0 (True).Stair_At = W0 (False).Stair_At
                      and then W1 (True).Stair_At = W0 (False).Stair_At
                      and then D_Back = 0 and then D_Bouts = 0 and then Left_B = 0 and then N_Bouts > 10
                      and then Saved_Half and then Saved_Ok,
                      "built as planned (" & Img (Off) & " off, " & Img (Unlaid) & " rows unlaid, " & Img (Stray)
                      & " astray), no pit; the stairs stand where they stood (" & Img (W0 (True).Stairs) & " of them), no"
                      & " column of the floor differs (" & Img (Floor_Changed) & "); **its path laid last metre first, the"
                      & " square stands the same** (" & Img (D_Back) & " block columns differ), and laid a stone at a time ("
                      & Img (N_Bouts) & " bouts, " & Img (D_Bouts) & " differ), saved and loaded with a landing half made"
                      & " (the same bytes, the same steps still to make)");
            end;
         end loop;
         Set_Corner_Steps (False);
         Set_Corner_Whole (False);
      end;
      Set_Path_Steps (False);
   end;
end Square_Walk_Checks;
