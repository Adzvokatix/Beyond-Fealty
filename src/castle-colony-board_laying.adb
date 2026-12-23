separate (Castle.Colony)
package body Board_Laying is
   --  Floor cells run in a snake in world space, including on
   --  diagonal lots. Never join the two far-apart door thresholds
   --  or carry a payment round a corner into the next run.
   type Strip is record
      Start, Axis : Vec3;
      N : Positive;
   end record;

   function At_Cell (S : Strip; J : Positive) return Vec3 is
     (S.Start + S.Axis * (0.25 * Float (J - 1)));

   function Course (H : Positive) return Strip is
      Hs : House_Rec renames Houses (H);
      First : constant Positive := Working_Index (Hs);
      Dir : constant Integer := (if Hs.Raze then -1 else 1);
      S : Strip;
      function Point (K : Positive) return Vec3 is
        ((0.25 * (Float (BP (K).X) + 0.5), 0.25 * (Float (BP (K).Y) + 0.5), Pad_Z (Hs.F)));
   begin
      Blueprint_Of (H);
      S := (Point (First), (Float (Hs.F.Ux), Float (Hs.F.Uy), 0.0), 1);
      for J in 2 .. Lay_Blocks loop
         declare
            K : constant Integer := First + (J - 1) * Dir;
         begin
            exit when K not in 1 .. Hs.Floor_N;
            if J = 2 then
               declare
                  D : constant Vec3 := (Point (K) - S.Start) * 4.0;
               begin
                  exit when Dot (D, D) /= 1.0;
                  S.Axis := D;
               end;
            end if;
            exit when At_Cell (S, J) /= Point (K);
            S.N := J;
         end;
      end loop;
      return S;
   end Course;

   function Count (H : Positive) return Positive is (Course (H).N);

   function Near (S : Strip; P, Q : Vec3) return Boolean is
     (Flat_Dist (P, Q) in 0.55 .. 0.82 and then abs (P.Z - Q.Z) < 0.02
      and then abs (Dot (P - Q, S.Axis)) <= 0.07);

   --  Drop_Emptied has closed the yard and waited for all stock and
   --  claims to leave. The fittings still stand on the boards. Their
   --  existing two saved flags are the dismantling order for a stack.
   function Front (F : CB.House; C : Positive) return Boolean is
     (Y_V (F, Cells (C).Centre) < Float (F.D - 1) / 2.0);

   function Fixture (Hs : House_Rec) return Natural is
      Other_Wall : Natural := 0;
   begin
      if Hs.Raze and then Hs.Zone > 0 and then Is_Store (Hs.F) then
         for C in 1 .. N_Cells loop
            declare
               Item : Cell renames Cells (C);
            begin
               if Item.Zone = Hs.Zone and then Item.Closed and then Item.Made
                 and then Item.Fit in Shelf | Meat_Barrel | Water_Barrel
                 and then Item.Count = 0 and then Item.Incoming = 0 and then Item.Outgoing = 0
               then
                  --  Fit_Storehouse orders cells by column. Clear one
                  --  wall outwards and the opposite wall on the way back.
                  if Front (Hs.F, C) then
                     return C;
                  end if;
                  Other_Wall := C;
               end if;
            end;
         end loop;
      end if;
      return Other_Wall;
   end Fixture;

   function Aisle (F : CB.House; C : Positive) return Vec3 is
     (Y_Inward (F) * (if Front (F, C) then 1.0 else -1.0));

   function Pin (F : CB.House; C : Positive) return Vec3 is
      Rack : constant Boolean := Cells (C).Fit = Shelf;
      P : constant Vec3 := Fit_Wall (C);
      --  Draw_Pin braces 15 cm in front of the mark. Match the
      --  40 cm shelf or the near hoop of a 55 cm diameter barrel.
      Z : constant Float := (if Rack then 0.73 elsif Cells (C).Second then 1.20 else 0.64);
   begin
      return Vec3'(P.X, P.Y, Cells (C).Centre.Z + Z) + Aisle (F, C) * (if Rack then 0.25 else 0.125);
   end Pin;

   function Strip_Fitting (H : Positive) return Boolean is
      Hs : House_Rec renames Houses (H);
      C : constant Natural := Fixture (Hs);
   begin
      if C = 0 then
         return False;
      end if;
      declare
         Input : constant Castle.Recipes.Fit_Line := Fit_Of (Cells (C).Fit);
      begin
         if Input.Input = Wood then
            Hs.Lying (Wood) := Hs.Lying (Wood) + Input.Amount * Blocks_Per (Wood);
         end if;
      end;
      if Cells (C).Second then
         Cells (C).Second := False;
      else
         Cells (C).Made := False;
      end if;
      Zones_Ver := Zones_Ver + 1;
      return True;
   end Strip_Fitting;

   function Plan (I, H : Positive; Hands : out Vec3) return Boolean is
      M : Member renames Band (I);
      S : constant Strip := Course (H);
      N : constant Positive :=
        (if Houses (H).Raze or else M.Carried > 0 then S.N
         else Positive'Max (1, Integer'Min (S.N, Houses (H).Lying (Wood))));
      Across : constant Vec3 := (S.Axis.Y, -S.Axis.X, 0.0);
      Mid : constant Positive := (N + 1) / 2;
      Flank : constant Vec3 :=
        (if Dot (M.Pos - S.Start, Across) >= 0.0 then Across else Across * (-1.0));
      --  Leave a metre between the hands of builders on the same run.
      Places : constant array (1 .. 3) of Integer := [Mid, Mid + 4, Mid - 4];
   begin
      declare
         C : constant Natural := Fixture (Houses (H));
         Offsets : constant array (1 .. 5) of Float := [0.0, 0.20, -0.20, 0.36, -0.36];
      begin
         if C > 0 then
            Hands := Pin (Houses (H).F, C);
            for Offset of Offsets loop
               declare
                  P : Vec3 := Hands + Aisle (Houses (H).F, C) * 0.76
                    + Y_Along (Houses (H).F) * Offset;
               begin
                  P.Z := Pad_Z (Houses (H).F);
                  if Route_To (M, P, Refuse => True)
                    and then Flat_Dist (Route_Feet (M), Hands) in 0.56 .. 0.92
                    and then Panel_Stand_Clear (I, Route_Feet (M))
                  then
                     return True;
                  end if;
               end;
            end loop;
            return False;
         end if;
      end;
      for J of Places loop
         if J in 1 .. N then
            Hands := At_Cell (S, J);
            if (for all K in 1 .. N_Members =>
                  I = K or else Band (K).Site /= H or else Band (K).State not in To_Site | Raising
                  or else Flat_Dist (Band (K).Spot, Hands) >= 0.95)
            then
               for Side in 1 .. 2 loop
                  declare
                     P : constant Vec3 := Hands + Flank * (if Side = 1 then 0.70 else -0.70);
                  begin
                     if Panel_Stand_Clear (I, P) and then Route_To (M, P, Refuse => True)
                       and then Near (S, Route_Feet (M), Hands)
                       and then Panel_Stand_Clear (I, Route_Feet (M))
                     then
                        return True;
                     end if;
                  end;
               end loop;
            end if;
         end if;
      end loop;
      return False;
   end Plan;

   function On_Strip (S : Strip; M : Member) return Boolean is
      L : constant Float := Dot (M.Spot - S.Start, S.Axis) * 4.0;
   begin
      return L in 0.0 .. Float (S.N - 1) and then M.Spot = At_Cell (S, 1 + Integer (L))
        and then Near (S, M.Pos, M.Spot);
   end On_Strip;

   function Current (I : Positive) return Boolean is
      M : Member renames Band (I);
      S : constant Strip := Course (M.Site);
      C : constant Natural := Fixture (Houses (M.Site));
   begin
      if C > 0 then
         return M.Spot = Pin (Houses (M.Site).F, C) and then Flat_Dist (M.Pos, M.Spot) in 0.55 .. 0.93;
      end if;
      if M.Spot.Z = S.Start.Z then
         return On_Strip (S, M);
      end if;
      --  Keep a single conventional approach available on a crowded
      --  lot. It cannot spend a different run after a walk, or advance
      --  the floor while another builder is kneeling on this strip.
      return M.Spot = S.Start - (0.0, 0.0, 0.125)
        and then (for all J in 1 .. N_Members =>
                    Band (J).Site /= M.Site or else Band (J).State /= Raising
                    or else not On_Strip (S, Band (J)));
   end Current;

   --  Sum work only while the crew is at this strip. One worker
   --  advances the blueprint, invalidating every old mark together.
   function Shared_Work (I : Positive; Render : Boolean := False) return Float is
      M : Member renames Band (I);
      S : constant Strip := Course (M.Site);
      --  Interpolate each contribution in member order so that both
      --  ends of one plank move together even at different work rates.
      function Amount (B : Member) return Float is
        (B.Work + (if Render then Blend * Tick_S * Work_Rate (B, House_Raising) else 0.0));
      Done : Float := 0.0;
   begin
      if not Houses (M.Site).Raze and then On_Strip (S, M) then
         for J in 1 .. N_Members loop
            if Band (J).Site = M.Site and then Band (J).State = Raising
              and then not Band (J).Is_Dead and then Band (J).Carried = 0
              and then Band (J).Site_Patch = 0 and then On_Strip (S, Band (J))
            then
               Done := Done + Amount (Band (J));
            end if;
         end loop;
         return Done;
      end if;
      return Amount (M);
   end Shared_Work;

   function Stroke (I : Positive) return Worksite.Stroke is
      M : Member renames Band (I);
      Hs : House_Rec renames Houses (M.Site);
      S : constant Strip := Course (M.Site);
      Axis : constant Natural := (if S.Axis.X /= 0.0 then 1 else 3);
      C : constant Natural := Fixture (Hs);
   begin
      if C > 0 then
         if Helping (I) or else not Current (I) then
            return Worksite.At_Rest;
         end if;
         return (Worksite.Draw_Pin, M.Spot, Float'Min (1.0, Shared_Work (I, Render => True) / Lay_S), 1);
      end if;
      if not On_Strip (S, M) or else (not Hs.Raze and then Hs.Lying (Wood) = 0)
        or else (Hs.Raze and then Helping (I))
      then
         return Worksite.At_Rest;
      end if;
      return ((if Hs.Raze then Worksite.Lift_Board else Worksite.Lay_Board), M.Spot,
              Float'Min (1.0, Shared_Work (I, Render => True) / Lay_S), Axis);
   end Stroke;
end Board_Laying;
