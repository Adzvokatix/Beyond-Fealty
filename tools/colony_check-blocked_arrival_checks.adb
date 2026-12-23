--  Follow the kit cart on the same meadow with and without a new
--  wall across its approach. Its intended stand remains clear.
separate (Colony_Check)
procedure Blocked_Arrival_Checks is
   Kit_Cart : constant := 2;                       --  (and the number of its horse)
   Walk_S   : constant Positive := 3;              --  the seconds they have walked when the wall goes up
   Body_M   : constant := 1.1;                     --  no bed or horse reaches further than this from its middle

   Now                    : Long_Float := 0.0;     --  (a clock of its own: Hours is left as it is)
   Stand, Lord_Stand      : Vec3;                  --  where each cart ends with nothing in the way,
   Free_Cart, Free_Horse  : Vec3;                  --  and the kit cart and its horse, so, at Walk_S
   Was_Cart, Was_Horse    : Vec3;                  --  with a wall to come: those two a second before it,
   Last_Cart, Down_Cart   : Cart_View;             --  at the last step in tow, and at the first out of it
   Last_Horse, Down_Horse : Horse_View;
   Down_At                : Natural := 0;          --  that first step out of tow (0: there has been none)
   Stand_Free             : Boolean := False;      --  at it, nobody where the cart was to stand
   Lead, Walled_At        : Natural;               --  who leads the cart; the step the wall goes up at
   Lord_At, Lead_At       : Vec3;
   Front                  : Float := Float'Last;   --  the foremost foot, hoof or bed
   Beyond, West, East     : Float;                 --  the stands' near edge, and the wall's two faces
   Short_By               : Float;                 --  how far short of the wall the kit cart and its horse are

   --  (the arrival section's, with the arrival on)
   procedure Found is
   begin
      Reset;
      Now := 16.0 * 24.0 + 9.0;
      Set_Curing (True);
      Set_Arrival (True);
      Set_Arrival_M (40.0);
      Set_Needs (False);
      Set_Demand_Chain (False);
      Meadow;
      Place_Stake ((6.0, 32.0, Ground_M), 13, 42);
   end Found;

   procedure Go (Seconds : Natural; Each_Step : access procedure := null) is
   begin
      for S in 1 .. Seconds loop
         Now := Now + 1.0 / 60.0;
         Advance (1.0, Now, Each_Step);
      end loop;
   end Go;

   function At_Text (P : Vec3) return String is ("(" & Img (P.X, 2) & ", " & Img (P.Y, 2) & ")");

   --  What a cart's bed asks of its ground (Bed_Fits), for Half metres each way from P: level turf with
   --  nothing on it or over it, no zone's and by no path.
   function Open_Ground (P : Vec3; Half : Float) return Boolean is
     (not Near_Path (P.X, P.Y, Half + 1.0)
      and then (for all X in B (P.X - Half) .. B (P.X + Half) =>
                  (for all Y in B (P.Y - Half) .. B (P.Y + Half) =>
                     Get (X, Y, Ground_Row - 1) in Grass | Dirt
                     and then Zone_On ((Float (X) + 0.5) * 0.25, (Float (Y) + 0.5) * 0.25) = 0
                     and then (for all Z in Ground_Row .. Ground_Row + Cart_Up_B + 6 => Get (X, Y, Z) = Air))));

   --  How far off the nearest of the band is.
   function Nearest (P : Vec3) return Float is
      D : Float := Float'Last;
   begin
      for I in 1 .. Members loop
         D := Float'Min (D, Flat (Where (I), P));
      end loop;
      return D;
   end Nearest;

   function A_Way (From, To : Vec3) return Boolean is
     (Castle.Nav."=" (Castle.Nav.Plan (From, To).Result, Castle.Nav.Found));

   --  How far from P the way member I is on ends (far off: it is on none).
   function Way_End (I : Natural; P : Vec3) return Float is
     (if I = 0 or else Route_Of (I).N = 0 then 999.0
      else Flat (Route_Of (I).Pts (Route_Of (I).N).P, P));

   --  Its bed of timber in the world where it is, the whole of it and once.
   function On_Its_Bed (C : Cart_View) return Boolean is
     (Count_In (B (C.At_P.X) - 4, B (C.At_P.Y) - 4, B (C.At_P.X) + 3, B (C.At_P.Y) + 3,
                Ground_Row - 1 + Cart_Up_B, Ground_Row - 1 + Cart_Up_B, Log) = Cart_Long_B * Cart_Wide_B);

   --  Looks after every step, not every second: where the cart was drawn to is where the step before left it,
   --  and a horse left standing by a cart is moved off it within the second (Keep_Horses).
   procedure Watch is
      C : constant Cart_View := Cart_Of (Kit_Cart);
   begin
      if Cart_Of (1).Towed then
         Lord_At := Cart_Of (1).At_P;
      end if;
      if Down_At > 0 then
         return;
      elsif C.Towed then
         Last_Cart := C;
         Last_Horse := Horse (Kit_Cart);
      else
         Down_At := Ticks;
         Down_Cart := C;
         Down_Horse := Horse (Kit_Cart);
         Lead_At := Where (Lead);
         Stand_Free := Nearest (Stand) > 1.5;
      end if;
   end Watch;
begin
   Put_Line ("a cart cut off on its way in:");
   Found;
   Go (Walk_S);
   Free_Cart := Cart_Of (Kit_Cart).At_P;
   Free_Horse := Horse (Kit_Cart).At_P;
   for S in Walk_S + 1 .. 240 loop
      Go (1);
      exit when Arrival_Of.In_At >= 0.0;
   end loop;
   Stand := Cart_Of (Kit_Cart).At_P;
   Lord_Stand := Cart_Of (1).At_P;
   Check (Arrival_Of.In_At >= 0.0 and then Arrival_Of.Stood (Kit_Cart) not in No_Cart | Where_It_Started
          and then not Cart_Of (Kit_Cart).Towed and then On_Its_Bed (Cart_Of (Kit_Cart))
          and then Horse (Kit_Cart).Cart = 0 and then Flat (Free_Cart, Stand) > 15.0,
          "control, nothing in the way: the kit cart, at " & At_Text (Free_Cart) & " after " & Img (Walk_S)
          & " seconds, is drawn on to its stand at " & At_Text (Stand) & ", " & Img (Flat (Free_Cart, Stand), 1)
          & " m off, and set down there, its horse led out");

   Found;
   Go (Walk_S - 1);
   Was_Cart := Cart_Of (Kit_Cart).At_P;
   Was_Horse := Horse (Kit_Cart).At_P;
   Go (1);
   Last_Cart := Cart_Of (Kit_Cart);
   Last_Horse := Horse (Kit_Cart);
   Lead := Last_Cart.By;
   Lord_At := Cart_Of (1).At_P;
   Check (Flat (Last_Cart.At_P, Free_Cart) < 0.001 and then Flat (Last_Horse.At_P, Free_Horse) < 0.001
          and then Cart_Of (1).Towed and then Last_Cart.Towed and then Last_Cart.Kit and then Lead > 0
          and then Last_Cart.Horse = Kit_Cart and then Last_Horse.Cart = Kit_Cart
          and then Last_Horse.Led_By = Lead and then Last_Horse.In_Hand
          and then Flat (Was_Cart, Last_Cart.At_P) > 0.5 and then Flat (Was_Horse, Last_Horse.At_P) > 0.5
          and then Way_End (Lead, Stand) < 3.5,
          "the same band again: the kit cart at " & At_Text (Last_Cart.At_P) & " and its horse at "
          & At_Text (Last_Horse.At_P) & ", as in the control, have moved " & Img (Flat (Was_Cart, Last_Cart.At_P), 2)
          & " and " & Img (Flat (Was_Horse, Last_Horse.At_P), 2) & " m in the last second, and the way their leader"
          & " is on ends " & Img (Way_End (Lead, Stand), 1) & " m from that stand, behind it");

   for I in 1 .. Members loop
      Front := Float'Min (Front, Where (I).X);
   end loop;
   for K in 1 .. 2 loop
      Front := Float'Min (Front, Float'Min (Cart_Of (K).At_P.X, Horse (K).At_P.X) - Body_M);
   end loop;
   --  a metre thick, on the block grid, half way between the foremost of them and the stands
   --  (a way in 40 m long fits on this meadow from the stake's east alone, so X tells the wall's two sides)
   Beyond := Float'Max (Stand.X, Lord_Stand.X) + Body_M;
   West := Float'Floor ((Beyond + Front - 1.0) * 2.0) / 4.0;
   East := West + 1.0;
   Short_By := Float'Min (Last_Cart.At_P.X, Last_Horse.At_P.X) - Body_M - East;
   Fill (West, 0.0, East, Float (W_B) * 0.25, Ground_Row, Ground_Row + 11, Granite);
   Changed_World;
   Walled_At := Ticks;
   Check (West - Beyond >= 2.0 and then Front - East >= 2.0 and then Short_By > 8.0
          and then Open_Ground (Stand, 1.5) and then Open_Ground (Lord_Stand, 1.5)
          and then Nearest (Stand) > 1.5 and then Nearest (Lord_Stand) > 1.5
          and then A_Way (Stake, Stand) and then Lead > 0 and then not A_Way (Where (Lead), Stand)
          and then Open_Ground (Last_Cart.At_P, 4.0) and then Nearest (Last_Cart.At_P) > 2.0,
          "a wall goes up right across the meadow, x " & Img (West, 2) & " to " & Img (East, 2) & ", clear of the"
          & " foremost foot by " & Img (Front - East, 1) & " m, of the kit cart and its horse by " & Img (Short_By, 1)
          & " m and of the stands by " & Img (West - Beyond, 1) & " m; both stands are as open as they were, the kit"
          & " cart's with a way to it from the stake and none from its leader, and there is open turf 4 m every way"
          & " round the kit cart");

   Go (3, Watch'Access);
   Check (Down_At > 0 and then Down_At - Walled_At <= Tick_Hz and then Stand_Free
          and then Down_Cart.Here and then Down_Cart.By = 0 and then Down_Cart.Horse = 0
          and then Down_Horse.Here and then Down_Horse.Cart = 0 and then Down_Horse.Led_By = 0
          and then Lead > 0 and then Leading_Horse (Lead) = 0
          and then Down_Horse.At_P.X > East and then Flat (Down_Horse.At_P, Last_Horse.At_P) < 4.0
          and then Cart_Of (Kit_Cart).At_P = Down_Cart.At_P and then On_Its_Bed (Cart_Of (Kit_Cart)),
          "its way lost, the kit cart is out of tow " & Img (Down_At - Walled_At) & " steps after the wall and stays"
          & " on a bed of its own, nobody where it was to stand; its horse is out of the shafts at "
          & At_Text (Down_Horse.At_P) & ", last led to " & At_Text (Last_Horse.At_P) & ", and nobody leads it");
   --  (a cart set down where it is goes to the nearest corner of the block grid: within 0.18 m)
   Check (Down_At > 0 and then Down_Cart.At_P.X > East and then Flat (Down_Cart.At_P, Last_Cart.At_P) <= 0.18,
          "and it is set down by the last place it was drawn to, on its own side of the wall: last in tow at "
          & At_Text (Last_Cart.At_P) & ", set down at " & At_Text (Down_Cart.At_P) & ", "
          & Img (Flat (Down_Cart.At_P, Last_Cart.At_P), 2) & " m from it"
          & (if Down_At = 0 then " (it never was)"
             elsif Flat (Down_Cart.At_P, Stand) < 0.3
             then ": across the wall, on the stand it had no way to, " & At_Text (Stand)
             elsif Down_Cart.At_P.X <= East then ": across the wall" else ""));
   Check (Down_At > 0 and then Lead_At.X > East and then Flat (Lead_At, Last_Horse.At_P) < 3.0,
          "the former leader stays by the horse when the camp is cut off");
   Check (not Cart_Of (1).Towed and then Cart_Of (1).At_P.X > East and then On_Its_Bed (Cart_Of (1))
          and then Cart_Of (1).Salt = Cart_Salt_Lb and then Flat (Lord_At, Cart_Of (1).At_P) <= 0.18,
          "the lord's cart keeps its salt by its last place in tow " & At_Text (Lord_At)
          & ", parked at " & At_Text (Cart_Of (1).At_P));

   --  Leave the road walkable at the wheels, but make the cart's
   --  own footprint unsuitable for a bed. Valid turf elsewhere must
   --  not let it slide sideways or return to the intended stand.
   Found;
   Go (Walk_S);
   declare
      X : constant Integer := B (Free_Cart.X);
      Y : constant Integer := B (Free_Cart.Y);
      Turf : constant Material := Get (X, Y, Ground_Row - 1);
      Saved_World : Snapshot;
      Loaded : Boolean;
   begin
      Test_World.Set (X, Y, Ground_Row - 1, Granite);
      Fill (West, 0.0, East, Float (W_B) * 0.25, Ground_Row, Ground_Row + 11, Granite);
      Changed_World;
      Go (3);
      Check (Cart_Of (Kit_Cart).Towed and then Cart_Of (Kit_Cart).By = Lead
             and then Leading_Horse (Lead) = Kit_Cart and then Horse (Kit_Cart).Cart = Kit_Cart
             and then Flat (Cart_Of (Kit_Cart).At_P, Free_Cart) < 1.0
             and then Flat (Horse (Kit_Cart).At_P, Free_Horse) < 1.0,
             "no bed at the wheels keeps the team together through a retry");
      Take (Saved_World);
      declare
         Stamp : constant Long_Float := Now;
         Waiting : constant Bytes := Save;
         Stopped : constant Vec3 := Cart_Of (Kit_Cart).At_P;
         procedure Free_Bed is
         begin
            Test_World.Set (X, Y, Ground_Row - 1, Turf);
            Changed_World;
            Go (3);
         end Free_Bed;
         procedure Restore is
         begin
            Give_Back (Saved_World);
            Now := Stamp;
            Load (Waiting, Loaded);
            Check (Loaded and then Save = Waiting, "reload the waiting team with the same route and clock");
         end Restore;
      begin
         Free_Bed;
         Check (not Cart_Of (Kit_Cart).Towed and then Flat (Cart_Of (Kit_Cart).At_P, Stopped) <= 0.18
                and then On_Its_Bed (Cart_Of (Kit_Cart)) and then Horse (Kit_Cart).Cart = 0,
                "restoring just the turf lets the cart park where it stopped");
         declare
            Straight : constant Bytes := Save;
         begin
            Restore;
            Free_Bed;
            Check (Save = Straight, "the same final bytes after parking from the saved wait");
         end;
         Restore;
         Fill (West, 0.0, East, Float (W_B) * 0.25, Ground_Row, Ground_Row + 11, Air);
         Changed_World;
         Go (6);
         Check (Cart_Of (Kit_Cart).Towed and then Flat (Cart_Of (Kit_Cart).At_P, Stopped) > 1.0
                and then Flat (Cart_Of (Kit_Cart).At_P, Stopped) < 8.0,
                "opening the route instead lets the horse pull the unparked cart on");
      end;
   end;
   Reset;
   Meadow;
end Blocked_Arrival_Checks;
