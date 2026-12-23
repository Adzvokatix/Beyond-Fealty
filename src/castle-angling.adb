package body Castle.Angling is
   use type Castle.Math.Vec3;

   function All_In (Kit : Rods) return Boolean is
     (for all R of Kit => R.Doing = On_Rack);

   function Held_By (Kit : Rods; Worker : Positive) return Natural is
   begin
      for K in Slot loop
         if Kit (K).Hand = Worker then
            return K;
         end if;
      end loop;
      return 0;
   end Held_By;

   function Free (Kit : Rods; Bank : FG.Ground_Id; Place : Slot) return Boolean is
     (for all R of Kit => R.Bank /= Bank or else R.Place /= Place);

   function Valid (Kit : Rods; List : FG.Grounds; Members : Natural) return Boolean is
   begin
      for K in Slot loop
         declare
            R : Loan renames Kit (K);
         begin
            if (R.Hand = 0) /= (R.Doing in On_Rack | Dropped) or else R.Hand > Members
              or else (R.Bank = 0) /= (R.Place = 0)
              or else (R.Lake > 0 and then (R.Bank > 0 or else
                         (not Seeking (R.Doing) and then not On_Line (R))))
              or else (R.Lake = 0 and then R.Doing in To_Door .. Hanging)
              or else (R.Bank > 0 and then
                (R.Doing not in Outing or else R.Place > List (R.Bank).Count))
              or else (if R.Doing in Dropped .. Picking_Up then R.Loose.Z <= 0.0
                       else R.Loose /= (0.0, 0.0, 0.0))
            then
               return False;
            end if;
            for Other in Slot'First .. K - 1 loop
               if (R.Hand > 0 and then Kit (Other).Hand = R.Hand)
                 or else (R.Bank > 0 and then Kit (Other).Bank = R.Bank and then Kit (Other).Place = R.Place)
                 or else (R.Lake > 0 and then Kit (Other).Lake = R.Lake)
               then
                  return False;
               end if;
            end loop;
         end;
      end loop;
      return True;
   end Valid;

   procedure Withdraw (Kit : in out Rods; Bank : FG.Ground_Id) is
   begin
      for R of Kit loop
         if R.Bank = Bank then
            R.Bank := 0;
            R.Place := 0;
         end if;
      end loop;
   end Withdraw;

   function In_Hand (Doing : Step; Progress : Float) return Boolean is
     (case Doing is
         when On_Rack | To_Rack | Dropped | To_Dropped => False,
         when Taking | Picking_Up => Progress >= Grip_At,
         when Putting_Back => Progress < Release_At,
         when others => True);

   procedure Let_Go (Rod : in out Loan; At_Feet : Castle.Math.Vec3; Progress : Float) is
      Lot : constant Natural := (if On_Line (Rod) then Rod.Lake else 0);
   begin
      if In_Hand (Rod.Doing, Progress) then
         Rod := (Doing => Dropped, Loose => At_Feet, Lake => Lot, others => <>);
      elsif Rod.Doing in Dropped .. Picking_Up then
         Rod := (Doing => Dropped, Loose => Rod.Loose, Lake => Lot, others => <>);
      else
         Rod := (others => <>);
      end if;
   end Let_Go;
end Castle.Angling;
