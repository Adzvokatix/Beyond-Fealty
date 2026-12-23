separate (Castle.Colony)
procedure Die (I : Positive) is
   M : Member renames Band (I);
begin
   if M.State in To_Drink | Drinking then
      M.Cell := 0;
   elsif M.State in To_Eat | To_Seat then
      Unreserve_Food (M);
   elsif M.State = Eating and then M.Seat = Dining_Seat then
      --  Release the stool. The served portion has already been counted.
      M.Seat := 0;
   end if;
   if M.State in To_Butcher | Butchering then
      Unreserve_Butcher (M);
   end if;
   if M.State in To_Store | Storing and then M.Cell in 1 .. N_Cells then
      Cells (M.Cell).Incoming := Cells (M.Cell).Incoming - Natural'Min (Cells (M.Cell).Incoming, M.Carried);
      if Cells (M.Cell).Count = 0 and then Cells (M.Cell).Incoming = 0 and then Cells (M.Cell).Outgoing = 0 then
         Cells (M.Cell).Kind := Nothing;
      end if;
      M.Cell := 0;
   end if;
   if M.Carry = Carcass then
      Note_Drop (M, Its_Carrier_Died);
      Drop_Carcass (M);
   elsif M.State in Verge_Trip then
      Bundle.Ground := M.Pos;
   end if;
   if M.Carry = Ladder and then M.Carried > 0 then
      N_Ladders_Lost := N_Ladders_Lost + M.Carried;      --  (lost with the rest of what it carried)
   end if;
   if Loan.Slot > 0 and then Trains (Loan.Slot).Leader = I then
      if M.Carried = 1 and then M.Carry = Wood then
         --  This log has already left its stack or the cart.
         declare
            K : constant Positive := Loose_Timber.Slot (Dropped => True);
         begin
            Piles (K) := (Centre => M.Pos, Count => 1, Clear_First => True, others => <>);
            Loose_Timber.Check;
         end;
      end if;
      Early_Hauls.Leave_Team;
   end if;
   Anglers.Abandon (I);
   --  The line (if any) has taken its own fish back already.
   if M.Carry = Fish and then M.Carried > 0 then
      Lake_Collections.Drop (M);
   end if;
   Release (M, I);
   M.Site := 0;
   M.Ladder_Of := 0;
   M.Lift_Tick := 0;
   M.Use_For := For_Store;
   M.Prey := 0;
   Cuts.Clear (M.Fresh);
   M.Carry := Nothing;
   M.Carried := 0;
   M.Grain := 0;
   M.Produce := (others => <>);
   M.Route.N := 0;
   M.Pace := 0.0;
   M.Fends := False;
   M.State := Idle;
   M.Is_Dead := True;
   Lake_Posts.Leave (I);
   if M.Role in Priest | Lord and then Word.Stage in On_Rounds | Returning_Word then
      for P of Band (1 .. N_Members) loop
         if P.Why = In_Conversation then
            P.Why := Nothing_Yet;
         end if;
      end loop;
      Word := (others => <>);
      Visit_Tries := 0;
   end if;
   Scaffolds.Drop (I);
   M.Stage := Worksite.No_Scaffold;
   M.Stage_Tick := 0;
   M.Wing := 0;
   M.Side_Tick := 0;
   M.Side_Goal := 0;
   M.Prev_Side := 0;
   M.Rung_Site := 0;
   M.Climb_Tick := 0;
   --  Recover tools in their current condition, including a delivery.
   M.Shelved := EQ.Empty;
   for T in EQ.Tool loop
      if M.Gear (T) then
         Put_Back (T, M.Uses (T));
         M.Gear (T) := False;
         M.Uses (T) := 0;
      end if;
   end loop;
   if M.Parcel.In_Hand then
      Put_Back (M.Parcel.Which, M.Parcel.Uses);
      M.Parcel := (others => <>);
   end if;
   N_Deaths := N_Deaths + 1;
   for J in 1 .. N_Members loop
      if J /= I and then not Band (J).Is_Dead then
         Band (J).Mood := Float'Max (0.0, Band (J).Mood - Mood_Grief);
      end if;
   end loop;
end Die;
