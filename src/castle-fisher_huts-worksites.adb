with Castle.Dims; use Castle.Dims;

package body Castle.Fisher_Huts.Worksites is
   package B renames Castle.Buildings;
   package Shore renames Castle.Fishing_Banks.Lake_Shores;
   use type Nav.Outcome, Shore.Verdict;
   Block_M : constant := 1.0 / Float (Blocks_Per_Meter);

   function In_Pad (F : B.House; U, V : Integer) return Boolean is
     (B.Under_Drawn (F, Float (U), Float (V), Float (B.Apron_B)));

   function Ladder_Foot (P : Plan; Rear : Boolean; Stand_Off_B : Float) return Vec3 is
      --  Hovel Clear_Of_Door chooses the left stretch on a tie.
      --  This plan has a central door and its ridge runs along U.
      F : B.House renames P.Frame;
      U : constant Float := Float (F.Openings (1).Offset - 1) * 0.5;
      V : constant Float := (if Rear then Float (F.D - 1) + Stand_Off_B else -Stand_Off_B);
      X, Y : Float;
   begin
      --  Turn before adding the world origin, just like the builder.
      B.Fore_Turn (F, U, V, X, Y);
      return (Center_M (F.Fx) + (X * Float (F.Ux) + Y * Float (F.Vx)) * Block_M,
              Center_M (F.Fy) + (X * Float (F.Uy) + Y * Float (F.Vy)) * Block_M, P.Centre.Z);
   end Ladder_Foot;

   function Access_To_Work
     (P : Plan; Within : Nav.Region; Stand_Off_B : Float;
      Budget : Positive := 512) return Verdict
   is
      --  Like the shore approach, keep a worker's half-width outside
      --  the future walls. Ground within them may still need grading.
      Half : constant := (Shore.Hut_M + Nav.Cell_M) * 0.5;
      Frame : constant Nav.Footprint := (P.Centre, P.U, Half, Half);
      Row : Integer;
      Result : Shore.Verdict;

      function Walk (A, B : Vec3) return Boolean is
         R : constant Nav.Route :=
           Nav.Plan (A, B, Budget => Budget, Wade => 0, Within => Within, Refuse => True, Avoid => Frame);
      begin
         return R.Result = Nav.Found and then R.N > 0
           and then R.Pts (1).P = A and then R.Pts (R.N).P = B
           and then (for all I in 2 .. R.N => Nav.Clear_Of (R.Pts (I - 1).P, R.Pts (I).P, Frame));
      end Walk;
   begin
      Result := Shore.Work_Footing (P.Landing, Within, Row);
      if Result in Shore.Unheld | Shore.Beyond_Map then
         return Unheld;
      elsif Result /= Shore.Suitable or else Row /= P.Frame.Pad then
         return Landing_Blocked;
      end if;
      for Rear in Boolean loop
         declare
            Feet : Vec3 := Ladder_Foot (P, Rear, Stand_Off_B);
            Blocked : constant Verdict := (if Rear then Rear_Blocked else Front_Blocked);
         begin
            Result := Shore.Work_Footing (Feet, Within, Row);
            if Result in Shore.Unheld | Shore.Beyond_Map then
               return Unheld;
            elsif Result /= Shore.Suitable or else abs (Row - P.Frame.Pad) > Nav.Climb_B then
               return Blocked;
            end if;
            Feet.Z := Float (Row) * Block_M;
            if not Walk (P.Landing, Feet) or else not Walk (Feet, P.Landing) then
               return Blocked;
            end if;
         end;
      end loop;
      return Clear;
   end Access_To_Work;
end Castle.Fisher_Huts.Worksites;
