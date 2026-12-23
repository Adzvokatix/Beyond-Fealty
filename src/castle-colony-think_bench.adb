separate (Castle.Colony)
function Think_Bench (I : Positive) return Boolean is
   M : Member renames Band (I);
   P : constant EQ.Project := Joinery_Task (I);
   K : constant Item_Kind := Joinery_Input (P);
   Direct : constant Boolean := Supply_Order (P);
   Landing : constant Boolean := Direct or else Uses_Shed (P) or else P in EQ.Enclosure | EQ.Stock_Rack
     or else (Bench_Site > 0 and then Room_Of (Bench_Site) >= EQ.Screened);
   Goal : constant Vec3 := Work_Stance (P);
begin
   if Goal.Z < 0.0 then
      M.Why := No_Way;
      return False;
   elsif P = EQ.No_Project then
      --  A job order can disappear while the bench is being supplied.
      --  Walk the surplus back one log at a time when there is room.
      if Staged_Wood = 0 or else M.Carried > 0 or else not Room_For (Wood) then
         return False;
      end if;
   elsif Needs_Load (P) then
      if M.Carried = 0 then
         --  Keep the working stance clear for a carrier. The reservation
         --  may itself be the last free log, even as the shift ends.
         if Workshop_Delivery.Hand = 0 and then not Give_Comes (I, For_Joiner)
           and then not (Direct and then Bringer_Up (For_Joiner) and then Free_For_Building (Wood) > 0)
         then
            if Free_For_Building (K) = 0 then
               M.Why := (if K = Straw then No_Thatch else No_Timber);
               return False;
            end if;
            return Go_Take (I, K, 1, For_Fitting);
         end if;
         declare
            Meet : constant Vec3 := (if Landing then Shed_Landing (Bench_Site) else Goal);
         begin
            M.Why := Log_Coming;
            if Flat_Dist (M.Pos, Meet) > (if Landing then 0.4 else Give_Near_M) and then Route_To (M, Meet) then
               M.State := Strolling;
               M.Wait := 0.5;
            else
               M.State := Idle;
               M.Wait := Give_Wait_S;
            end if;
         end;
         return True;
      elsif M.Use_For /= For_Fitting or else M.Carry /= K then
         return False;
      end if;
   elsif M.Carried > 0 then
      return False;
   end if;

   if not Route_To (M, Goal) then
      M.Use_For := For_Store;
      M.Why := No_Way;
      M.Wait := 4.0;
      return M.Carried = 0;
   end if;
   M.State := To_Bench;
   M.Project := P;
   M.Spot := Bench_Top (P);
   M.Work := 0.0;
   return True;
end Think_Bench;
