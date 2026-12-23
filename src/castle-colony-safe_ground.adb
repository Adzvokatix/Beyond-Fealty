separate (Castle.Colony)
package body Safe_Ground is
   --  Reserve enough ground for the largest of the loads, including
   --  the ends of an inverted trestle and a deer's outstretched legs.
   Landing_Radius : constant Float := Carcass_Radius;

   --  Use the full footprint, including corners. A load still on
   --  the way reserves its landing even on perfectly empty grass.
   function Clear (P : Vec3; Radius : Float; Except : Natural := 0) return Boolean is
      Row : constant Integer := B (P.Z) - 1;
   begin
      if Row < 0 or else Near_Path (P.X, P.Y, Radius + 0.35)
        or else (for some J in 1 .. N_Members =>
                   J /= Except and then Band (J).State in Verge_Trip
                   and then Flat_Dist (P, Band (J).Spot) <= Radius + Landing_Radius)
        or else (for some C of Carcasses (1 .. N_Carcasses) =>
                   C.Used and then C.Lying and then Flat_Dist (P, C.Centre) <= Radius + Carcass_Radius)
        or else By_Canvas (P) or else Waiting_For_Clearance (P, Radius)
        or else Cart_On_Block (B (P.X), B (P.Y), Margin => 4)
        or else (for some H in 1 .. N_Horses => Horses (H).Here and then Flat_Dist (P, Horses (H).P) < 2.0)
      then
         return False;
      end if;
      for X in B (P.X - Radius) .. B (P.X + Radius) loop
         for Y in B (P.Y - Radius) .. B (P.Y + Radius) loop
            if Mat (X, Y, Row) not in Grass | Dirt | Gravel or else Mat (X, Y, Row + 1) not in Air | Tall_Grass
              or else Zone_Of_Block (X, Y) > 0 or else House_On_Block (X, Y) > 0
            then
               return False;
            end if;
         end loop;
      end loop;
      return True;
   end Clear;

   function Landing (I : Positive; P : Vec3) return Boolean is
     (Clear (P, Landing_Radius, Except => I) and then
        (for all J in 1 .. N_Piles =>
           Flat_Dist (Piles (J).Centre, P) > Landing_Radius + 0.8
           or else (Piles (J).Count = 0 and then Loose_Timber.Coming (J) = 0)));

   function Send (I : Positive) return Boolean is
      M : Member renames Band (I);
   begin
      --  Sample about once per metre along a contour. Scan outward
      --  so a small level shelf between two steps is not skipped.
      for R in 2 .. 24 loop
         for D in 0 .. 6 * R - 1 loop
            declare
               A : constant Float := Float (D) * Ada.Numerics.Pi / Float (3 * R);
               X : constant Float := M.Pos.X + Float (R) * Cos (A);
               Y : constant Float := M.Pos.Y + Float (R) * Sin (A);
               P : constant Vec3 := (X, Y, Castle.Nav.Surface_Z (X, Y));
            begin
               if abs (P.Z - M.Pos.Z) <= 3.0 and then Landing (I, P)
                 and then Route_To (M, P, Refuse => True) and then M.Goal = P
               then
                  M.State := To_Verge;
                  if M.Carry = Carcass then
                     Carcasses (M.Prize).Aside := True;
                  end if;
                  M.Spot := P;
                  M.Work := 0.0;
                  return True;
               end if;
            end;
         end loop;
      end loop;
      return False;
   end Send;

   procedure Step (I : Positive) is
      M : Member renames Band (I);
      Goal : constant Vec3 := M.Spot;
      Deer : constant Boolean := M.Carry = Carcass;
      Ok : Boolean;

      procedure Redirect is
      begin
         --  A deer in hand goes back through Think. A piece of
         --  furniture belongs to this carrier until it touches down.
         if not Deer then
            if Send (I) then
               return;
            end if;
            Bundle.Ground := M.Pos;
            Remember_Failure (M, Table_Fail);
         end if;
         M.State := Idle;
         M.Wait := 0.2;
      end Redirect;
   begin
      if M.State = To_Verge then
         if (M.Replan or else Tick_N >= M.Check_Tick) and then not Landing (I, Goal) then
            Ok := False;
         else
            Keep_Route_Good (M, Ok);
         end if;
         if not Ok or else M.Goal /= Goal then
            Redirect;
            return;
         elsif not Walk (M, Goal, 0.0, Scale => (if Deer then 0.7 else 1.0)) then
            return;
         end if;
         M.State := Lowering_Load;
         M.Work := 0.0;
      end if;
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.Work < (if Deer then Lift_Carcass_S else Take_S) then
         return;
      end if;
      --  A new road or a cart may have taken the reserved spot.
      if Flat_Dist (M.Pos, M.Spot) > 0.3 or else abs (M.Pos.Z - M.Spot.Z) > 0.3
        or else not Landing (I, M.Spot)
      then
         Redirect;
         return;
      elsif Deer then
         declare
            K : constant Positive := M.Prize;
         begin
            Drop_Carcass (M);
            Carcasses (K).Centre := M.Spot;
         end;
      else
         Bundle.Ground := M.Spot;
      end if;
      M.State := Idle;
      M.Wait := 0.2;
   end Step;
end Safe_Ground;
