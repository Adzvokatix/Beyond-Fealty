separate (Castle.Colony)
procedure Release (M : in out Member; I : Positive) is
begin
   M.Hunt_Z := 0;
   M.Lead := 0;
   M.Row_Z := 0;
   M.Hearth_H := 0;
   M.Bee_Z := 0;
   M.Bee_Tree := 0;
   M.Bee_Task := No_Bees;
   if M.Muck_From > 0 then
      if M.Muck_Full then
         --  The lift already debited the heap. Leave this spadeful
         --  beside the worker, including on a reassignment or death.
         declare
            D : Muck_Store renames Zones (M.Muck_From).Dung;
         begin
            D.Dropped := Farm_Day + 1;
            D.Loose := M.Pos;
            M.Muck_Full := False;
            Zones_Ver := Zones_Ver + 1;
         end;
      end if;
      M.Muck_From := 0;
   end if;
   M.Farm_Z := 0;
   M.Pass := 0;
   --  A helper called away before collecting a pick must reconsider
   --  the shared work after the interruption, even if a pick is free.
   if Pick_Trip (M) and then not M.Gear (EQ.Pickaxe) then
      M.Duty := Hands_Free;
   end if;
   if M.State in To_Carcass | Lifting_Carcass then
      Leave_Kill (M, I);
   end if;
   if Rack_Move.Relief = I then
      Rack_Move.Relief := 0;
   elsif Rack_Move.Hand = I then
      if Rack_Move.Phase = RD.Folding then
         Rack_Move := (Phase => RD.Installed, Target => Rack_Move.Origin, others => <>);
      elsif M.State in Carry_Rack_Load | Set_Rack_Load then
         Rack_Move.Loose := M.Pos;
      elsif M.State = Join_Rack then
         Rack_Move.Loose := RD.Set_Down (Rack_Move.Target, Rack_Move.Next);
      end if;
      Rack_Move.Hand := 0;
      if Rack_Move.Relief /= 0 then
         --  The dropped load still has priority. The next worker
         --  must be free to recover it instead of waiting at the bed.
         declare
            Helper : Member renames Band (Rack_Move.Relief);
         begin
            Helper.State := Idle;
            Helper.Route.N := 0;
            Helper.Wait := 0.0;
            Rack_Move.Relief := 0;
         end;
      end if;
   end if;
   if M.State in Tent_Job then
      for T of Bindings loop
         if T.Hand = I then
            T.Hand := 0;
         end if;
      end loop;
   elsif M.State in Camp_Trip then
      --  A carrier only releases a lifted bundle on an interruption.
      --  Leave it at the bearer for another hand to recover.
      for P of Tent_Kit loop
         if P.Hand = I then
            if M.State in To_Pitch | Unrolling then
               P.Loose := M.Pos;
            end if;
            P.Hand := 0;
         end if;
      end loop;
   end if;
   M.After_Rack := Reconsider;
   Free_Ladder_Log (M);
   Cancel_Kit (M, I);
   Set_Down_Table (M);
   M.Project := EQ.No_Project;
   M.Supply_To := 0;
   if M.Use_For = For_Workshop then
      M.Use_For := For_Store;
   end if;
   if M.State in To_Take | Taking and then M.Cell in 1 .. N_Cells then   --  what it was to take, given back
      declare
         C : Cell renames Cells (M.Cell);
      begin
         C.Outgoing := C.Outgoing - Natural'Min (C.Outgoing, M.Due);
         if C.Count = 0 and then C.Incoming = 0 and then C.Outgoing = 0 then
            C.Kind := Nothing;
         end if;
      end;
      M.Cell := 0;
      M.Due := 0;
   end if;
   if M.Bush > 0 and then Bushes (M.Bush).Reserved_By = I then
      Bushes (M.Bush).Reserved_By := 0;
      if Share_On then                      --  (another of its pickers has it now)
         for J in 1 .. N_Members loop
            if J /= I and then not Band (J).Is_Dead and then Band (J).Bush = M.Bush
              and then Band (J).State in To_Bush | Picking
            then
               Bushes (M.Bush).Reserved_By := J;
               exit;
            end if;
         end loop;
      end if;
   end if;
   M.Bush := 0;
   if M.Tree > 0 and then Trees (M.Tree).Reserved_By = I then
      Trees (M.Tree).Reserved_By := 0;
   end if;
   M.Tree := 0;
   if M.Pile > 0 and then M.State in To_Pile | Lifting and then Piles (M.Pile).Claimed > 0 then
      Piles (M.Pile).Claimed := Piles (M.Pile).Claimed - 1;
   end if;
   --  A change of trade leaves the delivery in progress.
   if M.State not in To_Store | Storing or else M.Cell /= 0 then
      M.Pile := 0;
   end if;
   Leave_Sweepings (M);
   if M.Other_Feed or else Stall_Care (M) then
      M.Other_Feed := False;
      M.Use_For := For_Store;
   end if;
   M.Patch := 0;
   M.Site_Seg := 0;
   M.Site_M := 0;
   M.Site_Laid := 0;
   M.Site_Patch := 0;                    --  (the house it is building is its still)
end Release;
