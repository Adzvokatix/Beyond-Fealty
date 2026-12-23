separate (Castle.Colony)
function Faces_Lodge (H : Positive) return Boolean is
   House : House_Rec renames Houses (H);
   F : CB.House renames House.F;

   function Ready (Z : Positive) return Boolean is
     (Zones (Z).Purpose = Hunting_Lodge and then Works_At_Node (Z, Hunter));

   function Beaten (X, Y : Integer) return Boolean is
      Top : constant Integer := Top_By (X, Y, F.Door_Row);
   begin
      return Top >= 0 and then Mat (X, Y, Top) = Footpath;
   end Beaten;

   --  Follow the middle of the door path as it was laid. A level
   --  diagonal way goes across one column per step. On a stair use
   --  the straight treads. Stop at the first lot across the street.
   Mid : constant Integer := (Way_Lo (F) + Way_Hi (F)) / 2;
   Slant : constant Boolean := F.Turn_Ground and then F.Turn /= 0
     and then abs (F.Door_Row - (F.Pad - 1)) <= Retain_Over_B;
   Front : Natural := 0;
begin
   if not Lodge_Orders or else House.Zone not in 1 .. N_Zones
     or else Zones (House.Zone).Kind /= Habitation_Zone or else Craft_Quarter (House.Zone)
     or else F.Door_Run = 0 or else (for all Z in 1 .. N_Zones => not Ready (Z))
   then
      return False;
   end if;

   for T in 1 .. Front_Most (F) + Pile_Frontage_B loop
      declare
         U : constant Integer := Mid + (if Slant then Across_Way (F, T) else 0);
         X : constant Integer := H_X (F, U, -T);
         Y : constant Integer := H_Y (F, U, -T);
         Z : constant Natural := Zone_Of_Block (X, Y);
      begin
         if Front = 0 then
            if T > Front_Most (F) or else (Z /= 0 and then Z /= House.Zone) then
               return False;
            elsif Path_Strip (X, Y) then
               if not Beaten (X, Y) then
                  return False;
               end if;
               Front := T;
            end if;
         elsif (T - Front) ** 2 * (if Slant then 2 else 1) > Pile_Frontage_B ** 2 then
            return False;
         elsif Z /= 0 then
            return Ready (Z);
         elsif not Beaten (X, Y) and then Rim_Zone_At (X, Y) = 0 then
            --  A second lane or the pile's retaining strip can
            --  intervene. Do not reach across unclaimed grass.
            return False;
         end if;
      end;
   end loop;
   return False;
end Faces_Lodge;
