separate (Castle.Colony)
--  The centre of the square can still hold a tree, the stake itself
--  or a step being dug out. Choose one real, dry floor nearby for
--  the round trip. A fishing trip and a hunt use the same rule.
function Square_Footing (Origin : out Vec3) return Boolean is
   package Nav renames Castle.Nav;
   Cx : constant Integer := Integer (Float'Floor (Stake_At.X * 2.0));
   Cy : constant Integer := Integer (Float'Floor (Stake_At.Y * 2.0));
   Best : Float := Float'Last;
   Floors : Nav.Floor_List;
   Count : Natural;
begin
   Origin := Stake_At;
   for I in Cx - 4 .. Cx + 4 loop
      for J in Cy - 4 .. Cy + 4 loop
         declare
            Px : constant Float := Float (I) * 0.5 + 0.25;
            Py : constant Float := Float (J) * 0.5 + 0.25;
            D2 : constant Float := (Px - Stake_At.X) ** 2 + (Py - Stake_At.Y) ** 2;
         begin
            if D2 < Best and then D2 <= 4.0 and then On_Own (I / 16, J / 16) then
               Nav.Floors_At (I, J, Count, Floors);
               for F in 1 .. Count loop
                  declare
                     Z : constant Float := Float (Floors (F).Z) * 0.25;
                     Dz : constant Float := Z - Stake_At.Z;
                  begin
                     if Floors (F).Speed > 0.0 and then Floors (F).Water = 0
                       and then abs Dz <= 1.0 and then D2 + Dz ** 2 < Best
                     then
                        Best := D2 + Dz ** 2;
                        Origin := (Px, Py, Z);
                     end if;
                  end;
               end loop;
            end if;
         end;
      end loop;
   end loop;
   return Best < Float'Last;
end Square_Footing;
