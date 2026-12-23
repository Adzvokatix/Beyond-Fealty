with Castle.Blocks; use Castle.Blocks;
with Castle.Dims;   use Castle.Dims;
with Castle.Fields; use Castle.Fields;
with Castle.Water;
with Castle.World_Blocks;

package body Castle.Fishing_Banks is
   use Castle.Maps;
   use Castle.Math;
   use type Castle.Nav.Outcome;
   package Nav renames Castle.Nav;
   package WB renames Castle.World_Blocks;
   package Water renames Castle.Water;

   function Feedback (Result : Finding) return String is
     (case Result is
         when Ready        => "Dry bank with room to cast",
         when Off_Map      => "Outside the map",
         when Unknown      => "Ground here has not been surveyed",
         when No_Water     => "Choose a spot beside a stream or river",
         when Wrong_Water  => "Lake fishing needs a fishing hut. Choose a stream or river",
         when Too_Shallow  => "The water is too shallow here",
         when Too_High     => "The bank is too high above the water",
         when Too_Steep    => "Choose a flatter stretch of bank",
         when No_Room      => "Leave room to stand, step back and cast",
         when Changed      => "The bank or water level has changed",
         when No_Path      => "No walking route to this bank");

   function On_Map (X, Y : Float) return Boolean is
     (X >= 0.0 and then X < Float (Size_M) and then Y >= 0.0 and then Y < Float (Size_M));
   function Cell (P : Float) return Integer is (Integer (Float'Floor (P / Nav.Cell_M)));
   function Middle (I : Integer) return Float is ((Float (I) + 0.5) * Nav.Cell_M);

   --  Same stack test as Nav.Inside, including a region just touching
   --  the near edge of a stack. Block_At alone gives air off the map.
   function Held (X, Y : Integer; Within : Nav.Region) return Boolean is
      SX : constant Integer := X / Nav.Cells_Per_Stack;
      SY : constant Integer := Y / Nav.Cells_Per_Stack;
      Side : constant := Float (Nav.Cells_Per_Stack) * Nav.Cell_M;
      Dx, Dy : Float;
   begin
      if X not in 0 .. Nav.Cells_XY - 1 or else Y not in 0 .. Nav.Cells_XY - 1 then
         return False;
      elsif Within.Stacks > 0 then
         if (SX - Within.SX) ** 2 + (SY - Within.SY) ** 2 > Within.Stacks ** 2 then
            return False;
         end if;
      elsif Within.R > 0.0 then
         Dx := Float'Max (0.0, Float'Max (Float (SX) * Side - Within.X, Within.X - Float (SX + 1) * Side));
         Dy := Float'Max (0.0, Float'Max (Float (SY) * Side - Within.Y, Within.Y - Float (SY + 1) * Side));
         if Dx ** 2 + Dy ** 2 > Within.R ** 2 then
            return False;
         end if;
      end if;
      return WB.Ground_Version (SX, SY) /= 0;
   end Held;

   --  Check plants and branches as well as the openings in the column
   --  summary. Thin grass and grain let body and tackle through.
   function Open_Column (I, J, From, Top : Integer) return Boolean is
     (Top < Height_B and then
        (for all K in From .. Top =>
            WB.Block_At (I, J, K).Mat in Air | Castle.Blocks.Water | Tall_Grass | Wild_Grain | Wild_Vegetables));

   --  Only the top stretch can be a bank or hold the float. A tunnel
   --  underneath may be flooded without wetting our feet.
   function Read (X, Y : Integer; Within : Nav.Region;
                  Allow_Path : Boolean := True; Clear_To : Natural := 0) return Reading is
      C : Water.Column;
      Known : Boolean;
      Depth, Level : Float;
      Live : Integer;
      Scale : constant := 1.0 / Float (Water.Unit * Blocks_Per_Meter);
      R : Reading := (Seen => True, others => <>);
   begin
      if not Held (X, Y, Within) then
         return R;
      end if;
      R.Lo := Height_B;
      R.Low := Float'Last;
      R.Depth := Float'Last;
      R.Source := True;
      for I in X * 2 .. X * 2 + 1 loop
         for J in Y * 2 .. Y * 2 + 1 loop
            WB.Ground (I, J, C, Known);
            if not Known then
               return R;
            end if;
            declare
               F : constant Integer := C.S (1).Floor;
            begin
               if C.N = 0 or else F <= 0 or else C.S (1).Ceil /= Height_B then
                  R.Status := No_Room;
                  return R;
               end if;
               declare
                  M : constant Material := WB.Block_At (I, J, F - 1).Mat;
               begin
                  if (M not in Bedrock .. Clay | Placer_Gravel and then (M /= Footpath or else not Allow_Path))
                    or else (Clear_To > 0 and then not Open_Column (I, J, F, Clear_To - 1))
                  then
                     R.Status := No_Room;
                     return R;
                  end if;
               end;
               R.Lo := Integer'Min (R.Lo, F);
               R.Hi := Integer'Max (R.Hi, F);
               Live := Water.Depth_At (I, J, F);
               if Live >= 0 then
                  Depth := Float (Live) * Scale;
               elsif Water.Is_Simulated (I / Chunk_B, J / Chunk_B) then
                  return R;  --  ground and water disagree on this floor
               elsif C.S (1).Water > 0 and then C.Rest > F * Water.Unit then
                  --  The generated water surface may cut its last block.
                  Depth := Float'Min (Float (C.S (1).Water) * 0.25,
                                     Float (C.Rest - F * Water.Unit) * Scale);
               else
                  Depth := Float (C.S (1).Water) * 0.25;
               end if;
               R.Wet := R.Wet or else Depth > 0.0;
               R.Source := R.Source and then C.Flowing and then C.Rest > F * Water.Unit
                 and then (Live < 0 or else Water.Rest_Level (I, J) > F * Water.Unit);
               R.Depth := Float'Min (R.Depth, Depth);
               Level := Float (F) * 0.25 + Depth;
               R.Low := Float'Min (R.Low, Level);
               R.High := Float'Max (R.High, Level);
               R.Level := R.Level + Level * 0.25;
            end;
         end loop;
      end loop;
      R.Status := Ready;
      return R;
   end Read;

   function Clear (X, Y, Row, Floor : Integer) return Boolean is
      Top : constant Integer := Floor + Integer (Float'Ceiling (Sweep_M * Float (Blocks_Per_Meter))) - 1;
   begin
      for I in X * 2 .. X * 2 + 1 loop
         for J in Y * 2 .. Y * 2 + 1 loop
            if not Open_Column (I, J, Row, Top) then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Clear;

   --  From the walking-cell centre, a straight cast reaches 2 m or
   --  1.5 m. The diagonal reaches 2.12 m. The hand holds the rod
   --  forward of the chest and the short line reaches beyond the tip.
   type Cast is record
      Dx, Dy : Integer range -1 .. 1;
      Steps  : Positive;
   end record;
   Long : constant := Integer (Float'Ceiling ((Hand_Ahead_M + Rod_M) / Nav.Cell_M));
   Short : constant := 3;
   Casts : constant array (Positive range <>) of Cast :=
     [(1, 0, Long), (0, 1, Long), (-1, 0, Long), (0, -1, Long),
      (1, 1, Short), (-1, 1, Short), (-1, -1, Short), (1, -1, Short),
      (1, 0, Short), (0, 1, Short), (-1, 0, Short), (0, -1, Short)];
   Back : constant := Integer (Step_Back_M / Nav.Cell_M);
   Reach : constant := Integer (Radius_M / Nav.Cell_M);
   Pad : constant := Reach + Long;

   function Possible (X, Y : Float; Place : Spot) return Boolean is
     (Sound_Cast (X, Y, Place, Still => False));

   function Sound_Cast (X, Y : Float; Place : Spot; Still : Boolean) return Boolean is
      P : Vec3 renames Place.Feet;
      Q : Vec3 renames Place.Target;

      function Inside (I : Integer) return Boolean is (I in 0 .. Nav.Cells_XY - 1);
   begin
      --  Validate floats before converting to integral cells or rows.
      if not On_Map (X, Y) or else not On_Map (P.X, P.Y) or else not On_Map (Q.X, Q.Y)
        or else P.Z not in 0.25 .. Float (Height_M) - Sweep_M
        or else Q.Z not in P.Z - Max_Drop_M .. P.Z
        or else Place.Depth_M not in Min_Depth_M .. Q.Z - 0.25
        or else not Place.Kind'Valid or else (if Still then Place.Kind /= Lake else Place.Kind not in Stream | River)
        or else not Place.Downstream'Valid
        or else Place.Head /= P + (0.0, 0.0, Head_M)
      then
         return False;
      end if;
      declare
         I : constant Integer := Cell (P.X);
         J : constant Integer := Cell (P.Y);
      begin
         if P.X /= Middle (I) or else P.Y /= Middle (J) or else P.Z * 4.0 /= Float'Floor (P.Z * 4.0)
           or else (I - Cell (X)) ** 2 + (J - Cell (Y)) ** 2 > Reach ** 2
         then
            return False;
         end if;
         for D of Casts loop
            if Q.X = Middle (I + D.Steps * D.Dx) and then Q.Y = Middle (J + D.Steps * D.Dy) then
               declare
                  N : constant Integer := (if D.Dx = 0 or else D.Dy = 0 then Long else D.Steps);
               begin
                  return Inside (I + N * D.Dx) and then Inside (J + N * D.Dy)
                    and then (for all K in 0 .. Back =>
                      (for all Side in -1 .. 1 =>
                         Inside (I - K * D.Dx - Side * D.Dy) and then Inside (J - K * D.Dy + Side * D.Dx)));
               end;
            end if;
         end loop;
         return False;
      end;
   end Sound_Cast;

   --  Two places along one bank. The whole swept rectangles, from
   --  a step inland to the float or rod tip, must be apart even at a bend.
   function Apart (A, B : Spot; Same_Bank : Boolean := True) return Boolean is
      function Start (P, Q : Float) return Float is
        (if P < Q then P - Step_Back_M elsif P > Q then P + Step_Back_M else P);
      function Tip (P, Q : Float) return Float is
        (if P < Q then P + Float'Max (Q - P, Hand_Ahead_M + Rod_M)
         elsif P > Q then P - Float'Max (P - Q, Hand_Ahead_M + Rod_M) else P);
      function End_X (S : Spot) return Float is
        (if S.Feet.Y = S.Target.Y then Tip (S.Feet.X, S.Target.X) else S.Target.X);
      function End_Y (S : Spot) return Float is
        (if S.Feet.X = S.Target.X then Tip (S.Feet.Y, S.Target.Y) else S.Target.Y);
      function Gap (P, Q, S, T : Float) return Float is
        (Float'Max (0.0, Float'Max (Float'Min (P, Q) - Float'Max (S, T),
                                   Float'Min (S, T) - Float'Max (P, Q))));
      Dx : constant Float := Gap (Start (A.Feet.X, A.Target.X), End_X (A),
                                  Start (B.Feet.X, B.Target.X), End_X (B));
      Dy : constant Float := Gap (Start (A.Feet.Y, A.Target.Y), End_Y (A),
                                  Start (B.Feet.Y, B.Target.Y), End_Y (B));
   begin
      return Dx ** 2 + Dy ** 2 >= Separation_M ** 2
        and then (not Same_Bank or else
                    (A.Target.X - A.Feet.X) * (B.Target.X - B.Feet.X)
                      + (A.Target.Y - A.Feet.Y) * (B.Target.Y - B.Feet.Y) > 0.0);
   end Apart;

   --  The patch is local to one request. Confirmation shares the
   --  geometric checks but only inspects one direction from one cell.
   function Probe (W : World; X, Y : Float; Within : Nav.Region;
                   Exact : access constant Spot := null;
                   Lake_Test : access function (P : Spot) return Finding := null) return Bank is
      X0 : constant Integer := Cell (X);
      Y0 : constant Integer := Cell (Y);
      Patch : array (0 .. Pad * 2, 0 .. Pad * 2) of Reading;
      Answer : Bank;
      Unseen : Boolean := False;

      --  Report the nearest cast that got furthest through the checks.
      --  In particular a wet alternative stance must not obscure a
      --  valid dry bank which is too high above the stream.
      type Stage is (Inland, Other_Water, At_Source, At_Bank, On_Dry_Land, On_Level_Ground, Casting);
      Best, Reached : Stage := Inland;

      function Look (I, J : Integer) return Reading is
         R : Reading renames Patch (I + Pad, J + Pad);
      begin
         if not R.Seen then
            R := Read (X0 + I, Y0 + J, Within);
         end if;
         return R;
      end Look;

      function Test (I, J : Integer; D : Cast; P : out Spot) return Finding is
         U : constant Integer := I + D.Steps * D.Dx;
         V : constant Integer := J + D.Steps * D.Dy;
         Z : Integer;
         Shoreline : Reading;

         function Room (A, B : Integer; Stand : Boolean) return Finding is
            R : constant Reading := Look (A, B);
         begin
            if R.Status /= Ready then
               return R.Status;
            elsif Stand and then R.Wet then
               return No_Room;
            elsif Stand and then (R.Lo < Z - 1 or else R.Hi > Z + 1 or else R.Hi - R.Lo > 1) then
               return Too_Steep;
            elsif not Stand and then (R.Hi > Z or else R.High > Float (Z) * 0.25) then
               return No_Room;
            elsif not Clear (X0 + A, Y0 + B, Integer (Float'Floor (R.High * 4.0)), Integer'Max (Z, R.Hi)) then
               return No_Room;
            end if;
            return Ready;
         end Room;
         Result : Finding;
      begin
         P := (others => <>);
         Reached := Inland;
         if X0 + U not in 0 .. Nav.Cells_XY - 1 or else Y0 + V not in 0 .. Nav.Cells_XY - 1 then
            return Off_Map;
         end if;
         declare
            K : constant Cell_Range := Idx ((X0 + U) / 2, (Y0 + V) / 2);
            T : Reading;
         begin
            if (Lake_Test = null and then W.Kind (K) = Lake)
              or else (Lake_Test /= null and then W.Kind (K) in Stream | River)
            then
               Reached := Other_Water;
               return Wrong_Water;
            elsif W.Kind (K) not in Stream | River | Lake or else W.Water (K) <= 0.0 then
               return No_Water;
            end if;
            Reached := At_Source;
            T := Look (U, V);
            if T.Status /= Ready then
               return T.Status;
            elsif not T.Source or else T.Depth < Min_Depth_M then
               return Too_Shallow;
            elsif T.High - T.Low > 0.25 then
               return Too_Steep;
            end if;
            Reached := At_Bank;
            Shoreline := Look (I, J);
            if Shoreline.Status /= Ready then
               return Shoreline.Status;
            elsif Shoreline.Wet then
               return No_Room;
            end if;
            Reached := On_Dry_Land;
            if Shoreline.Lo /= Shoreline.Hi or else Shoreline.High < T.High then
               return Too_Steep;
            end if;
            Reached := On_Level_Ground;
            if Shoreline.High - T.Low > Max_Drop_M then
               return Too_High;
            end if;
            Z := Shoreline.Hi;
            P := (Feet => (Middle (X0 + I), Middle (Y0 + J), Shoreline.High),
                  Head => (Middle (X0 + I), Middle (Y0 + J), Shoreline.High + Head_M),
                  Target => (Middle (X0 + U), Middle (Y0 + V), T.Level),
                  Kind => W.Kind (K), Depth_M => T.Depth, Downstream => W.Down (K));
         end;

         Reached := Casting;
         --  The stance, shoulders and a step back, including both
         --  corner cells for a diagonal step.
         for N in 0 .. Back loop
            for Side in -1 .. 1 loop
               Result := Room (I - N * D.Dx - Side * D.Dy, J - N * D.Dy + Side * D.Dx, True);
               if Result /= Ready then
                  return Result;
               end if;
            end loop;
         end loop;
         --  Even on the shorter straight casts the tip can swing
         --  beyond the float when the rod passes through horizontal.
         for N in 0 .. (if D.Dx = 0 or else D.Dy = 0 then Long else D.Steps) loop
            declare
               A : constant Integer := I + N * D.Dx;
               B : constant Integer := J + N * D.Dy;
            begin
               if D.Dx /= 0 and then D.Dy /= 0 then
                  for H in 1 .. 2 loop
                     Result := Room (A - (if H = 1 then D.Dx else 0), B - (if H = 2 then D.Dy else 0), N = 0);
                     if Result /= Ready then
                        return Result;
                     end if;
                  end loop;
               end if;
               if N > 0 then
                  Result := Room (A, B, False);
                  if Result /= Ready then
                     return Result;
                  end if;
               end if;
            end;
         end loop;
         return (if Lake_Test = null then Ready else Lake_Test (P));
      end Test;

      --  Remember alternative casts. The nearest spot might be in
      --  the middle of a bank with room for a pair only at the ends.
      type Option is record
         I, J : Integer range -Reach .. Reach;
         Direction : Positive range Casts'Range;
      end record;
      Previous : array (1 .. (if Exact = null and then Lake_Test = null then (2 * Reach + 1) ** 2 * Casts'Length else 0))
        of Option := [others => (0, 0, 1)];
      Count : Natural := 0;

      procedure Consider (I, J, D : Integer) is
         P : Spot;
         Result : constant Finding := Test (I, J, Casts (D), P);
      begin
         if Result = Unknown then
            Unseen := True;
         elsif Result /= Ready then
            if Count = 0 and then Reached > Best then
               Answer.Result := Result;
               Best := Reached;
            end if;
         elsif Lake_Test /= null then
            Answer := (Result => Ready, Count => 1, Rods => [P, others => <>]);
         else
            if Count = 0 then
               Answer := (Result => Ready, Count => 1, Rods => [P, others => <>]);
            end if;
            for K in 1 .. Count loop
               declare
                  Q : constant Option := Previous (K);
                  Aim : constant Cast := Casts (Q.Direction);
                  First : Spot :=
                    (Feet => (Middle (X0 + Q.I), Middle (Y0 + Q.J), 0.0),
                     Target => (Middle (X0 + Q.I + Aim.Dx * Aim.Steps),
                                Middle (Y0 + Q.J + Aim.Dy * Aim.Steps), 0.0),
                     others => <>);
               begin
                  if Apart (First, P) and then Test (Q.I, Q.J, Aim, First) = Ready then
                     Answer := (Ready, 2, [First, P]);
                     return;
                  end if;
               end;
            end loop;
            Count := Count + 1;
            Previous (Count) := (I, J, D);
         end if;
      end Consider;
   begin
      if not Held (X0, Y0, Within) then
         return (Result => Unknown, others => <>);
      end if;
      if Exact /= null then
         for D of Casts loop
            if Exact.Target.X = Middle (X0 + D.Dx * D.Steps)
              and then Exact.Target.Y = Middle (Y0 + D.Dy * D.Steps)
            then
               Answer.Result := Test (0, 0, D, Answer.Rods (1));
               if Answer.Result = Ready and then Answer.Rods (1) /= Exact.all then
                  Answer.Result := Changed;
               end if;
               return Answer;
            end if;
         end loop;
         return (Result => Changed, others => <>);
      end if;
      for R in 0 .. Reach loop
         for I in -R .. R loop
            for J in -R .. R loop
               if (abs I = R or else abs J = R) and then I ** 2 + J ** 2 <= Reach ** 2 then
                  for D in Casts'Range loop
                     Consider (I, J, D);
                     if Answer.Count = 2 or else (Lake_Test /= null and then Answer.Count = 1) then
                        return Answer;
                     end if;
                  end loop;
               end if;
            end loop;
         end loop;
      end loop;
      if Unseen and then Count = 0 then
         Answer.Result := Unknown;
      end if;
      return Answer;
   end Probe;

   --  One cheap pass over the metre map before asking for any block.
   --  A lake can meet a stream. Keep an anchor on the lake distinct.
   function Nearby (W : World; X, Y : Integer) return Finding is
      Radius : constant := (Reach + Long) / 2;
      Result : Finding := No_Water;
   begin
      if W.Kind (Idx (X, Y)) = Lake then
         return Wrong_Water;
      end if;
      for I in Integer'Max (0, X - Radius) .. Integer'Min (Size_M - 1, X + Radius) loop
         for J in Integer'Max (0, Y - Radius) .. Integer'Min (Size_M - 1, Y + Radius) loop
            case W.Kind (Idx (I, J)) is
               when Stream | River => return Ready;
               when Lake => Result := Wrong_Water;
               when others => null;
            end case;
         end loop;
      end loop;
      return Result;
   end Nearby;

   function Survey (W : World; X, Y : Float; Within : Nav.Region) return Bank is
      Area : Finding;
   begin
      if not On_Map (X, Y) then
         return (Result => Off_Map, others => <>);
      end if;
      if not Held (Cell (X), Cell (Y), Within) then
         return (Result => Unknown, others => <>);
      end if;
      Area := Nearby (W, Cell (X) / 2, Cell (Y) / 2);
      if Area /= Ready then
         return (Result => Area, others => <>);
      end if;
      return Probe (W, X, Y, Within);
   end Survey;

   function Confirm (W : World; Place : Spot; Within : Nav.Region) return Finding is
      P : aliased constant Spot := Place;
   begin
      if not On_Map (P.Feet.X, P.Feet.Y) or else not On_Map (P.Target.X, P.Target.Y) then
         return Off_Map;
      end if;
      return Probe (W, P.Feet.X, P.Feet.Y, Within, P'Access).Result;
   end Confirm;

   procedure Approach
     (W : World; From : Vec3; Place : Spot; Within : Nav.Region;
      Way : out Nav.Route; Result : out Finding; Budget : Positive := 12_000) is
   begin
      Way := (others => <>);
      Result := Confirm (W, Place, Within);
      if Result /= Ready then
         return;
      elsif not On_Map (From.X, From.Y) then
         Result := Off_Map;
      elsif not Held (Cell (From.X), Cell (From.Y), Within) then
         Result := Unknown;
      else
         Way := Nav.Plan (From, Place.Feet, Budget => Budget, Within => Within, Refuse => True);
         if Way.Result /= Nav.Found or else Way.N = 0 or else Way.Pts (Way.N).P /= Place.Feet
           or else Way.Pts (1).P.X /= From.X or else Way.Pts (1).P.Y /= From.Y
           or else abs (Way.Pts (1).P.Z - From.Z) > Float (Nav.Climb_B) * 0.25
         then
            Way := (others => <>);
            Result := No_Path;
         end if;
      end if;
   end Approach;
end Castle.Fishing_Banks;
