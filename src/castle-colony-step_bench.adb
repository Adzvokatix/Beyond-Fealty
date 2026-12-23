separate (Castle.Colony)
procedure Step_Bench (I : Positive) is
   M : Member renames Band (I);
   P : constant EQ.Project := M.Project;
   Goal : constant Vec3 := M.Goal;
   Delivering : constant Boolean := M.Use_For = For_Workshop;
   Ok : Boolean;

   procedure Leave is
   begin
      M.Project := EQ.No_Project;
      M.Supply_To := 0;
      M.Use_For := For_Store;
      M.State := Idle;
      M.Work := 0.0;
      M.Wait := 0.2;
   end Leave;

   procedure Unreachable is
   begin
      if Delivering then
         Remember_Failure (M, Give_Fail, Seconds => 600);
      end if;
      Leave;
      M.Why := No_Way;
      M.Wait := 4.0;
   end Unreachable;
begin
   --  The work belongs to the site. A change of carpenter leaves paid-in
   --  timber there. The log still in a worker's hands stays with that worker.
   if not Store_Stands
     or else (if Delivering then not Supply_Live (I) or else M.Carried /= 1 or else M.Carry /= Wood
              else not Is_Carpenter (I) or else not M.Gear (EQ.Builders_Roll) or else P /= Joinery_Task (I))
     or else Flat_Dist (M.Spot, (if Delivering then Drop_Point (P, Goal) else Bench_Top (P))) > 0.01
   then
      Leave;
      return;
   end if;
   if M.State = To_Bench then
      Keep_Route_Good (M, Ok);
      if not Ok then
         Unreachable;
         return;
      elsif not Walk (M, Goal, 0.0) then
         return;
      end if;
      M.State := At_Bench;
   end if;
   if Flat_Dist (M.Pos, Goal) > 0.18 or else Flat_Dist (M.Pos, M.Spot) > 0.90
     or else abs (M.Pos.Z - Work_Place (P).Z) > 0.55
   then
      Unreachable;
      return;
   end if;

   if P in EQ.Take_Blank | EQ.Take_Log then
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.Work >= Take_S then
         if P = EQ.Take_Log then
            Houses (Shop).Lean_To.Logs := Store_Of (Shop).Logs - 1;
         else
            Houses (Shop).Blanks := Rack_Logs (Shop) - 1;
         end if;
         Leave;
         M.Carry := Wood;
         M.Carried := 1;
         M.Use_For := For_Fitting;
      end if;
   elsif P = EQ.No_Project then
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.Work >= Take_S then
         if Staged_Wood > 0 and then Room_For (Wood) then
            declare
               Was_Fitted : constant Boolean := Staged_At > 0 and then Family_Workshop (Staged_At);
            begin
               Staged_Wood := Staged_Wood - 1;
               if Was_Fitted and then not Family_Workshop (Staged_At) then
                  Refit_Beds (Staged_At, Compact => False);
               end if;
            end;
            M.Carry := Wood;
            M.Carried := 1;
         end if;
         Leave;
      end if;
   elsif M.Carried > 0 then
      M.Work := M.Work + Tick_S * Work_Rate (M, Handling);
      if M.Work >= Put_In_S then
         if M.Carry = Joinery_Input (P) and then Needs_Load (P) then
            if P in EQ.Extension then
               Houses (Shop).Shed := EQ.Shed_Stage'Succ (Shed_Of (Shop));
            elsif P in EQ.Enclosure then
               Houses (Shop).Room := EQ.Room_Stage'Succ (Room_Of (Shop));
            elsif P in EQ.Frame_Store | EQ.Thatch_Store then
               Houses (Shop).Lean_To.Stage := WR.Store_Stage'Succ (Store_Of (Shop).Stage);
            elsif P = EQ.Stock_Store then
               Houses (Shop).Lean_To.Logs := Store_Of (Shop).Logs + 1;
            elsif P in EQ.Furniture then
               Houses (Shop).Cut_For := P;
               Houses (Shop).Boards := Table_Wood (Shop) + 1;
            elsif P = EQ.Stock_Rack then
               Houses (Shop).Blanks := Rack_Logs (Shop) + 1;
            else
               Staged_At := Bench_Site;
               Staged_Outside := Uses_Shed (P);
               Staged_Wood := Staged_Wood + 1;
               if P = EQ.Workbench and then Staged_Wood = 1 and then Staged_At > 0
                 and then Family_Workshop (Staged_At)
               then
                  Refit_Beds (Staged_At, Compact => True);
               end if;
            end if;
            M.Carried := M.Carried - 1;
            if M.Carried = 0 then
               M.Carry := Nothing;
            end if;
         end if;
         Leave;
      end if;
   elsif Needs_Load (P) then
      Leave;
   else
      M.Work := M.Work + Tick_S * Work_Rate (M, Castle.Recipes.Fitter_Work);
      if M.Work >= Castle.Recipes.Joinery_S (P) then
         --  Rechecking demand above prevents a second piece when a spare
         --  came back. Credit one unworn piece, never an extra loan.
         if P in EQ.Extension then
            Houses (Shop).Shed := EQ.Shed_Stage'Succ (Shed_Of (Shop));
         elsif P in EQ.Enclosure then
            if P in WR.Fitting and then not Clear_For_Fitting (WR.Footprint (Room_Plan (Shop), P)) then
               Leave;
               M.Wait := 2.0;
               return;
            end if;
            Houses (Shop).Room := EQ.Room_Stage'Succ (Room_Of (Shop));
            if P = EQ.Hang_Shutters and then Cargo_Steps then
               Houses (Shop).Lean_To.Wall := Find_Timber_Site (Shop).Wall;
            end if;
         elsif P in EQ.Frame_Store | EQ.Thatch_Store then
            if P = EQ.Frame_Store and then not Clear_For_Fitting (WR.Footprint (Store_Plan (Shop))) then
               Leave;
               M.Wait := 2.0;
               return;
            end if;
            Houses (Shop).Lean_To.Stage := WR.Store_Stage'Succ (Store_Of (Shop).Stage);
         elsif P in EQ.Furniture then
            Houses (Shop).Boards := Table_Wood (Shop) - Castle.Recipes.Timber (P);
            Houses (Shop).Cut_For := EQ.Make_Table;
            Bundle := (Ready => True, Kind => P, Source => Shop, others => <>);
         else
            Staged_Wood := Staged_Wood - Castle.Recipes.Timber (P);
         end if;
         if P = EQ.Workbench then
            if Staged_At = 0 then
               Bench_Stands := True;
            else
               Houses (Staged_At).Bench := True;
            end if;
         elsif P in EQ.Product then
            declare
               T : constant EQ.Tool := EQ.Output (P);
            begin
               if Staged_At = 0 then
                  Put_Back (T, 0);
               else
                  --  Walk the finished piece to the rack. The parcel
                  --  remains in the carpenter's hands on a job change.
                  M.Parcel := (Recipient => 0, Which => T, In_Hand => True, Uses => 0);
               end if;
               Made_Kit (T) := Made_Kit (T) + 1;
            end;
         end if;
         if (P = EQ.Make_Table or else (P in EQ.Product and then Staged_Outside))
           and then Room_Of (Shop) = EQ.Open_Shop
         then
            Houses (Shop).Room := EQ.Requested;
         end if;
         Used_Tool (M, EQ.Builders_Roll);
         Leave;
      end if;
   end if;
end Step_Bench;
