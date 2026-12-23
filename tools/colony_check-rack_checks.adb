with Castle.Caravan;
with Castle.Rack_Delivery;
separate (Colony_Check)
procedure Rack_Checks is
   package RD renames Castle.Rack_Delivery;
   package EQ renames Castle.Equipment;
   use type RD.Stage;
   use type EQ.Kit;
   use type Castle.Caravan.Rack_Load;
   use type Interfaces.Unsigned_8;
   Now : Long_Float;
   Wall_X : constant := 21.0;
   Dropped, Assembled, Lifted, Carried, After_Loan : Boolean := False;
   Once : Boolean := True;

   procedure Found (With_Cart : Boolean := True) is
   begin
      Reset;
      Meadow;
      Now := 16.0 * 24.0 + 9.0;
      Set_Arrival (With_Cart);
      Set_Arrival_M (40.0);
      Set_Curing (True);
      Set_Task_Tools (True);
      Set_Site_Tools (True);
      Set_Sickles (True);
      Set_Needs (False);
      Set_Demand_Chain (False);
      Set_Labour (False);
      Set_Beds (False);
      Place_Stake ((6.0, 32.0, Ground_M), 13, 42, With_Households => True);
   end Found;

   procedure Step is
   begin
      Now := Now + 1.0 / 60.0;
      Advance (1.0, Now);
   end Step;

   procedure Replay (What : String) is
      Snapshot : constant Bytes := Save;
      Ok : Boolean;
   begin
      Load (Snapshot, Ok);
      Check (Ok and then Save = Snapshot, "reload during " & What & " preserves every byte");
   end Replay;

   procedure Wall (Mat : Material) is
   begin
      Fill (Wall_X, 0.0, Wall_X + 1.0, Float (W_B) * 0.25, Ground_Row, Ground_Row + 11, Mat);
      Changed_World;
   end Wall;
begin
   Put_Line ("unloading the household tool rack:");
   Found (With_Cart => False);
   Step;
   Check (not Opening_Packs (2) and then RD.Standing (Rack_Work.Shipment)
          and then Rack_Stock (EQ.Bucket) = 4, "no procession needs no distant cart");

   Found;
   for Second in 1 .. 3 loop
      Step;
   end loop;
   Check (Cart_Of (2).Towed and then Cart_Of (2).At_P.X > Wall_X + 3.0
          and then Opening_Packs (2) and then not RD.Standing (Rack_Work.Shipment)
          and then Rack_Stock (EQ.Bucket) = 0 and then Kit_On_Rack (EQ.Bucket) = 4,
          "four actual buckets on the approaching bed and none at the square");
   for I in 1 .. Members loop
      if Can_Work (I) and then Owned_Kit (I) = EQ.Empty then
         Set_Job (I, Porter);
         Check (Owned_Kit (I) = EQ.Empty, "a new order on the road does not issue a tool");
         exit;
      end if;
   end loop;
   declare
      Original : constant Bytes := Save;
      Broken : Bytes := Original;
      Ok : Boolean;
   begin
      --  Header, phase, target, exposed load, two workers and loose
      --  position. Overstate the first pail without changing wear.
      if Original (Original'First) = 145 then
         Broken (Broken'First + 40) := 5;
         Load (Broken, Ok);
         Check (not Ok, "a fifth packed bucket is refused");
         Load (Original, Ok);
         Check (Ok and then Save = Original, "the unmodified procession still loads");
      else
         Check (False, "the opening uses the shipment header");
      end if;
   end;
   Wall (Granite);
   for Second in 1 .. 90 loop
      Step;
   end loop;
   Check (not Cart_Of (2).Towed and then Cart_Of (2).At_P.X > Wall_X + 1.0
          and then Opening_Packs (2) and then Rack_Stock (EQ.Bucket) = 0
          and then Rack_Work.Shipment.Next = Castle.Caravan.Pail_1,
          "a blocked cart keeps its load on the approach side");
   Replay ("the wait at a blocked approach");
   Wall (Air);
   for Second in 1 .. 1_200 loop
      Step;
      declare
         V : constant Rack_View := Rack_Work;
         S : RD.Shipment renames V.Shipment;
      begin
         if S.Phase = RD.Installed then
            exit;
         end if;
         Once := Once and then RD.Valid (S, Kit_On_Rack) and then Opening_Packs (2)
           and then (S.Hand = 0 or else (Can_Work (S.Hand) and then Owned_Kit (S.Hand) = EQ.Empty))
           and then (for all T in EQ.Tool =>
                       Rack_Stock (T) + RD.Packed (S, T) <= Kit_On_Rack (T));
         if V.Action = Lifting_Load and then not Lifted then
            Replay ("a lift");
            Lifted := True;
         elsif V.Action = Bearing and then S.Next in RD.Timber and then not Carried then
            Replay ("the frame crossing the square");
            Set_Job (S.Hand, (if Job_Of (S.Hand) = Hunter then Gatherer else Hunter));
            Dropped := Rack_Work.Shipment.Hand = 0 and then Rack_Work.Shipment.Loose.Z > 0.0
              and then Rack_Work.Shipment.Next = S.Next and then not Rack_Work.On_Bed (S.Next);
            Replay ("recovery of dropped boards");
            Carried := True;
         elsif V.Action = Assembling and then not Assembled then
            Replay ("joining the two halves");
            Assembled := True;
         end if;
         After_Loan := After_Loan or else (not RD.Standing (S) and then Rack_Stock (EQ.Bucket) > 0);
      end;
   end loop;
   Check (Once and then Lifted and then After_Loan, "one location per load and a bucket usable before assembly");
   Check (Carried and then Dropped and then Assembled, "another worker can finish a dropped frame");
   Check (Rack_Work.Shipment.Phase = RD.Installed and then not Opening_Packs (2),
          "all loads delivered and the cart released only after the last one");
   Replay ("the settled camp");
   Reset;
   Meadow;
end Rack_Checks;
