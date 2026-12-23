separate (Castle.Colony)
function Next_Near (I : Positive) return Boolean is
   M : Member renames Band (I);
   Bx : constant Integer := B (M.Pos.X);
   By : constant Integer := B (M.Pos.Y);
   Bz : constant Integer := B (M.Pos.Z);
   R  : constant Integer := (case M.Fetch is when Stone => 6, when Vegetables => 8, when others => 4);
   Best : Float := Float'Last;
   Got  : Boolean := False;
   --  (stone prised off a boulder on a path's strip: the next block of the strip's alone; the rest of
   --  the rock stands beside the path: Set_Path_Clear)
   Strip : constant Boolean := M.Fetch = Stone and then Rock_Strip (Integer (M.Tgt.X), Integer (M.Tgt.Y));
begin
   if M.Fetch = Water then
      return Source_At (Water, M.Tgt);
   end if;
   for X in Bx - R .. Bx + R loop
      for Y in By - R .. By + R loop
         for Z in Bz - 2 .. Bz + (if M.Fetch = Stone then 7 else 0) loop
            declare
               P : constant Block_Pos := (Integer_16 (X), Integer_16 (Y), Integer_16 (Z));
               D : constant Float := Flat_Dist (M.Pos, Centre_Of (P)) - 0.1 * Float (Z - Bz);
            begin
               --  A neighbour topping up a tray must leave the block
               --  promised to someone on the way to collect a pick.
               if D < Best and then Source_At (M.Fetch, P) and then (not Strip or else Rock_Strip (X, Y))
                 and then (M.Fetch /= Straw or else not Sickles
                           or else (Within_Sweep (M.Pos, Centre_Of (P)) and then not Taken (Straw, P, I)))
                 and then (M.Fetch /= Stone or else
                   (for all J in 1 .. N_Members => not Pick_Trip (Band (J)) or else Band (J).Tgt /= P))
               then
                  Best := D;
                  M.Tgt := P;
                  Got := True;
               end if;
            end;
         end loop;
      end loop;
   end loop;
   return Got;
end Next_Near;
