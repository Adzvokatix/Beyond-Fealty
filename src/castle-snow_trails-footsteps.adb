with Castle.Blocks; use Castle.Blocks;
with Castle.Colony;
with Castle.Dims;
with Castle.Water;
with Castle.World_Blocks;

package body Castle.Snow_Trails.Footsteps is
   package People renames Castle.Colony;
   Walkers : array (1 .. People.Max_Members) of Walker;

   procedure Restart is
   begin
      Clear;
      for W of Walkers loop
         Reset (W);
      end loop;
   end Restart;

   procedure Set_Snow (Depths : Castle.Climate.Level_Depths) is
      Previously : constant Boolean := Snowy;
   begin
      Weather (Depths);
      if not Previously and then Snowy then
         for W of Walkers loop
            Reset (W);
         end loop;
      end if;
   end Set_Snow;

   function Floor_At (X, Y, Near : Integer) return Natural is
      Col : Castle.Water.Column;
      Known : Boolean;
   begin
      --  Read the existing sky and floor summary. Never scan upward
      --  through the whole stack or request a new stack for a footstep.
      Castle.World_Blocks.Ground (X, Y, Col, Known);
      if Known then
         for J in 1 .. Col.N loop
            declare
               S : Castle.Water.Stretch renames Col.S (J);
            begin
               if S.Ceil = Castle.Dims.Height_B and then S.Water = 0 and then S.Floor > 0
                 and then abs (S.Floor - Near) <= 1
                 and then Castle.World_Blocks.Block_At (X, Y, S.Floor - 1).Mat in Bedrock .. Clay | Footpath
               then
                  return S.Floor;
               end if;
            end;
         end loop;
      end if;
      return 0;
   end Floor_At;

   procedure Step is
   begin
      for I in 1 .. People.Members loop
         if People.Doing (I) in People.Walking | People.Sneaking
           and then People.Mount_Of (I) = 0 and then not People.At_Home (I)
           and then not People.Changing_Rungs (I) and then not People.Scaffold_Walking (I)
         then
            Move (Walkers (I), People.Where (I), True, Floor_At'Access);
         else
            Reset (Walkers (I));
         end if;
      end loop;
   end Step;
end Castle.Snow_Trails.Footsteps;
