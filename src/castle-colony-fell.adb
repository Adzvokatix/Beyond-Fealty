separate (Castle.Colony)
procedure Fell (K : Positive; From : Vec3; By : Positive) is
   T    : Tree_Rec renames Trees (K);
   Base : constant Vec3 := Tree_Base (K);
   Dx   : Float := Base.X - From.X;
   Dy   : Float := Base.Y - From.Y;
   L    : constant Float := Sqrt (Dx * Dx + Dy * Dy);
   On_Square : constant Boolean := Camp_Square and then Tree_On_Square (K) and then not Tree_Spared (K);
   In_Box    : constant Natural := Tree_In_Box (K);     --  (a stockpile put down whole that it stands in: 0, none)
   On_Path   : constant Boolean := Tree_On_Path (K);    --  (its foot on a path's strip: Set_Path_Clear)

   --  Whether bark at (Bx, By, Bz), outside this tree's own trunk, is a
   --  neighbour's trunk: a branch drawn alone can cross a column where
   --  another tree of the same bark stands, and that trunk stays.
   function Neighbours_Trunk (Bx, By, Bz : Integer) return Boolean is
      I : constant Integer := Floor_Div (Bx, Tree_Cell_B);
      J : constant Integer := Floor_Div (By, Tree_Cell_B);
   begin
      if Find_Src = null
        or else (Bx in T.Info.Bx .. T.Info.Bx + T.Info.Trunk_W - 1
                 and then By in T.Info.By .. T.Info.By + T.Info.Trunk_W - 1)
      then
         return False;
      end if;
      declare
         N : constant Tree_Info := Find_Src (I, J);
      begin
         return N.Valid and then Bx in N.Bx .. N.Bx + N.Trunk_W - 1 and then By in N.By .. N.By + N.Trunk_W - 1
           and then Bz <= N.Bz + N.Trunk_H;
      end;
   end Neighbours_Trunk;

   procedure Take (Bx, By, Bz : Integer; M : Material) is
   begin
      if Bz > T.Info.Bz and then Mat (Bx, By, Bz) = M and then (T.Planted > 0 or else Shape_Src /= null or else M in Trunk)
        and then not (M in Trunk and then Neighbours_Trunk (Bx, By, Bz))
        and then not (M in Trunk and then N_Houses > 0 and then In_A_House (Bx, By, Bz, Timber => True))
      then
         Write_Src (Bx, By, Bz, Air_Block);
      end if;
   end Take;
begin
   if L > 0.01 then
      Dx := Dx / L;
      Dy := Dy / L;
   else
      Dx := 1.0;
      Dy := 0.0;
   end if;
   if T.Planted > 0 then
      Apple_Rows.Shape (K, Take'Access);
   elsif Shape_Src /= null then
      Shape_Src (T.I, T.J, Take'Access);
   else
      for Z in T.Info.Bz + 1 .. T.Info.Bz + T.Info.Trunk_H loop   --  no shape known: the trunk alone
         for X in T.Info.Bx .. T.Info.Bx + T.Info.Trunk_W - 1 loop
            for Y in T.Info.By .. T.Info.By + T.Info.Trunk_W - 1 loop
               Take (X, Y, Z, Mat (X, Y, Z));   --  only if it is trunk (below)
            end loop;
         end loop;
      end loop;
   end if;
   --  (on the square the colony was founded on it is taken out, stump and roots: its place is ground)
   if T.Planted > 0 or else On_Square or else In_Box /= 0 or else On_Path or else Tree_On_Camp_Lot (K) then
      Stump_Out (K);
   end if;
   T.Down := True;
   N_Felled := N_Felled + 1;
   if In_Box /= 0 then
      Box_Tree_Felled (In_Box);        --  (the places it stood in are the stockpile's to use)
   end if;
   if Sapling (K) then
      return;  --  clearing a whip yields no logs
   end if;
   declare
      R    : constant Float := Half_W (K) + 1.0;
      Px   : constant Float := Base.X + Dx * R;
      Py   : constant Float := Base.Y + Dy * R;
      Z    : constant Float := Castle.Nav.Surface_Z (Px, Py);
      Slot : constant Natural := Loose_Timber.Slot;
      Rest : Vec3 := (Px, Py, (if Z >= 0.0 then Z else Base.Z));
   begin
      if Slot > 0 then
         --  (felled on the square the colony was founded on, among others still standing: the highest
         --  floor where its logs fall may be another tree's top; they lie at its own foot's height then)
         if On_Square and then Z >= 0.0 and then abs (Z - Base.Z) > 1.5 then
            Rest.Z := Base.Z;
         --  (**where its feller can get to them**, Set_Logs_Reach: the highest floor there can be the top of
         --  something built, with no way onto it; then at the feller's own feet.  Asked of one who stands where
         --  it fells from, with the walking map's pieces first, so that what lies out of reach costs no search)
         elsif Logs_Reach_On and then By in 1 .. N_Members and then Flat_Dist (From, Band (By).Pos) < 0.01
           and then Castle.Nav."/="
             (Castle.Nav.Plan (From, Rest, Budget => 20_000, Within => Own_Region,
                               Refuse => True).Result, Castle.Nav.Found)
         then
            Rest := From;
         end if;
         Piles (Slot) := (Centre => Rest, Turn => Arctan (Dy, Dx), Count => Logs_Of (T.Info), Owner => By, others => <>);
         Loose_Timber.After_Cut (Slot, K, From);
      end if;
   end;
end Fell;
