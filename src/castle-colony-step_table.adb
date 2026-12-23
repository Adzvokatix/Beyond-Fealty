separate (Castle.Colony)
procedure Step_Table (I : Positive) is
   package FH renames Castle.Fisher_Huts;
   M : Member renames Band (I);
   Goal : constant Vec3 := M.Goal;
   Ok : Boolean;

   procedure Leave (Blocked : Boolean := False) is
   begin
      if Blocked then
         Set_Down_Table (M);
         Remember_Failure (M, Table_Fail);
         M.Why := No_Way;
      end if;
      M.State := Idle;
      M.Work := 0.0;
      M.Wait := 0.2;
   end Leave;

   function Offer (H : Positive; Second : Boolean) return Boolean is
   begin
      if not Wants_Piece (H, Second)
        or else not Route_To (M, (case Bundle.Kind is
                                     when EQ.Make_Shelves => Bed_Place (H, Second),
                                     when EQ.Make_Smoking_Rack => FH.Parcel_Approach (Fisheries.Layout (H)),
                                     when EQ.Make_Table | EQ.Make_Stool => Table_Stance (H)))
      then
         return False;
      end if;
      Bundle := (Ready => True, Kind => Bundle.Kind, Home => H, Second => Second, others => <>);
      M.State := To_Dwelling;
      M.Spot := Fitting_Place (H, Bundle.Kind, Second);
      M.Work := 0.0;
      return True;
   end Offer;

   --  Resume the interrupted delivery first. A new order, lost
   --  customer or blocked doorway can still serve the next home.
   function Find_Home return Boolean is
      Tried : array (1 .. N_Houses) of Boolean := [others => False];
      Best : Natural;
      Distance : Float;
      Shelf : constant Boolean := Bundle.Kind = EQ.Make_Shelves;
   begin
      if Bundle.Intended.Home > 0 and then Offer (Bundle.Intended.Home, Bundle.Intended.Second) then
         return True;
      end if;
      loop
         Best := 0;
         Distance := Float'Last;
         for H in Tried'Range loop
            if not Tried (H) and then Wants (H, Bundle.Kind)
              and then Flat_Dist (Stake_At, Fitting_Place (H, Bundle.Kind)) < Distance
            then
               Best := H;
               Distance := Flat_Dist (Stake_At, Fitting_Place (H, Bundle.Kind));
            end if;
         end loop;
         if Best = 0 then
            return False;
         end if;
         for Second in False .. (Shelf and then Houses (Best).Bunkmate /= 0) loop
            if (Best /= Bundle.Intended.Home or else Second /= Bundle.Intended.Second) and then Offer (Best, Second) then
               return True;
            end if;
         end loop;
         Tried (Best) := True;
      end loop;
   end Find_Home;

   --  The shoulder load is longer than the doorway is wide. Line it
   --  up outside and keep the carrier walking straight until both ends
   --  clear the jambs. The current goal already survives a save.
   function At_Rack return Boolean is
      P : constant FH.Plan := Fisheries.Layout (Bundle.Home);
      Next : Vec3;
   begin
      if Flat_Dist (M.Pos, FH.Parcel_Feet (P)) < 0.04 then
         return True;
      elsif Flat_Dist (Goal, FH.Parcel_Approach (P)) < 0.04 then
         Next := P.Inside;
      elsif Flat_Dist (Goal, P.Inside) < 0.04 then
         Next := FH.Parcel_Feet (P);
      else
         Leave (Blocked => True);
         return False;
      end if;
      if Flat_Dist (M.Pos, Goal) >= 0.04 or else not Route_To (M, Next) then
         Leave (Blocked => True);
      end if;
      return False;
   end At_Rack;

   function Return_To_Rack return Boolean is
      Rack : Furniture_Rack;
   begin
      if Bundle.From_Store = Store_House then
         return False;    --  keep it in place if the last request went away
      end if;
      Rack := Finished_Rack (Store_House, Bundle.Kind);
      if not Rack.Ready or else not Route_To (M, Rack_Stance (Rack, Bundle.Kind)) then
         return False;
      end if;
      Bundle := (Ready => True, Kind => Bundle.Kind, To_Store => Store_House, others => <>);
      M.State := To_Dwelling;
      M.Spot := Furniture_Place (Rack, Bundle.Kind);
      M.Work := 0.0;
      return True;
   end Return_To_Rack;

   function Dispatch return Boolean is
     (if Bundle.Intended.For_Stock then Return_To_Rack or else Find_Home
      else Find_Home or else Return_To_Rack);
begin
   if M.State in To_Dwelling | Erecting_Table and then
     (if Bundle.To_Store > 0 then Bundle.To_Store /= Store_House
      else not Wants_Piece (Bundle.Home, Bundle.Second)
        or else (Bundle.Kind = EQ.Make_Shelves
                 and then Flat_Dist (M.Spot, Shelf_Place (Bundle.Home, Bundle.Second)) > 0.01))
   then
      if not Dispatch then
         Leave (Blocked => True);
      end if;
      return;
   end if;
   if M.State in To_Bundle | To_Dwelling then
      Keep_Route_Good (M, Ok);
      if not Ok then
         Leave (Blocked => True);
         return;
      elsif not Walk (M, Goal, 0.0) then
         return;
      elsif Flat_Dist (M.Pos, Goal) > 0.30 or else abs (M.Pos.Z - Goal.Z) > 0.30 then
         Leave (Blocked => True);
         return;
      end if;
      if M.State = To_Dwelling and then Bundle.Home > 0
        and then Bundle.Kind = EQ.Make_Smoking_Rack and then not At_Rack
      then
         return;
      end if;
      M.State := (if M.State = To_Bundle then Taking_Table else Erecting_Table);
   end if;
   M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
   if M.State = Taking_Table then
      if M.Work >= Take_S then
         if Dispatch or else (Furniture_In_Way and then Safe_Ground.Send (I)) then
            Finished (Bundle.Kind) := 0;
         else
            Leave (Blocked => True);
         end if;
      end if;
   elsif Bundle.To_Store > 0 then
      if M.Work >= Take_S then
         Finished (Bundle.Kind) := Bundle.To_Store;
         Bundle := (others => <>);
         Leave;
      end if;
   elsif M.Work >= Assemble_S then
      if (case Bundle.Kind is
             when EQ.Make_Table => Clear_For_Fitting (Table_Box (Bundle.Home)),
             when EQ.Make_Smoking_Rack => Clear_For_Fitting (Smoke_Box (Bundle.Home)),
             when EQ.Make_Stool | EQ.Make_Shelves => True)
      then
         if Bundle.Kind = EQ.Make_Smoking_Rack then
            Houses (Bundle.Home).Smoking_Rack := True;
            Zones_Ver := Zones_Ver + 1;
         elsif Bundle.Kind = EQ.Make_Stool then
            --  Stowed inside the table footprint between meals.
            Houses (Bundle.Home).Stool := True;
         elsif Bundle.Kind = EQ.Make_Shelves then
            Houses (Bundle.Home).Shelves (Bundle.Second) := True;
         else
            Houses (Bundle.Home).Furnished := True;
         end if;
         Bundle := (others => <>);
         Leave;
      else
         --  Someone is crossing the floor. Leave the kit here for
         --  another attempt so a sleeper cannot pin the delivery hand.
         Leave (Blocked => True);
      end if;
   end if;
end Step_Table;
