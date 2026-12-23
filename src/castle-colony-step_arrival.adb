separate (Castle.Colony)
procedure Step_Arrival (I : Positive) is
   M     : Member renames Band (I);
   Scale : constant Float := Arrival_Pace / Float'Max (0.1, M.Speed);
   Ok    : Boolean;

   --  At its place: it begins as the band always has at the founding.
   procedure Home is
   begin
      M.State := Idle;
      M.Route.N := 0;
      M.Wait := 1.0 + 3.0 * Castle.Hash.Unit (M.Seed + 11);
   end Home;

   --  A leader cut off with a cart must not cross the obstacle on
   --  foot either. The ordinary arrival keeps its founding fallback.
   procedure On_Foot (To : Vec3; Stay_If_Blocked : Boolean := False) is
   begin
      M.State := Arriving;
      M.Goal := To;
      if not Route_To (M, To) then
         if not Stay_If_Blocked then
            M.Pos := To;
         end if;
         M.Prev := M.Pos;
         Home;
      end if;
   end On_Foot;
begin
   if M.State = Arriving and then Mount_Of (I) > 0 then
      declare
         H : Horse_Rec renames Horses (Mount_Of (I));
      begin
         if M.Work = 0.0 then
            Keep_Route_Good (M, Ok);
            if Ok then
               Ok := not Walk_On (M, 0.0, Scale);
               if Flat_Dist (H.P, M.Pos) > 0.0001 then
                  H.Turn := Arctan (M.Pos.Y - H.P.Y, M.Pos.X - H.P.X);
               end if;
               H.P := M.Pos;
            end if;
            if Ok then
               return;
            end if;
         end if;
         M.Work := M.Work + Tick_S;
         --  The horse stays put as the rider slides down its left
         --  side. Their last footfall here starts the walk to the fire.
         M.Pos := H.P + Vec3'(-Sin (H.Turn), Cos (H.Turn), 0.0)
           * (0.78 * Float'Min (1.0, M.Work / Dismount_S));
         if M.Work >= Dismount_S then
            H.Rider := 0;
            M.Work := 0.0;
            On_Foot (H.Goal);
         end if;
      end;
      return;
   end if;
   if M.State = Arriving then
      Keep_Route_Good (M, Ok);
      if not Ok then
         M.Pos := M.Goal;                          --  (the way gone: it is at its place, as the band was)
         M.Prev := M.Pos;
         Home;
         return;
      end if;
      if Walk_On (M, 0.0, Scale) then
         Home;
      else
         M.Spot := M.Pos + (0.0, 0.0, 0.8);
      end if;
      return;
   end if;

   --  Leading: the train whose leader it is
   for K in Trains'Range loop
      if Trains (K).Leader = I then
         declare
            T : Train_Rec renames Trains (K);

            --  A free bed at the destination matters only after the
            --  leader has walked the whole approach.
            procedure Set_Down (Reached_Stand : Boolean) is
               Row : Integer;
            begin
               if T.Cart in 1 .. N_Carts and then Carts (T.Cart).Towed then
                  declare
                     C  : Cart_Rec renames Carts (T.Cart);
                     Cx : constant Integer := Integer (Float'Rounding (T.Stand.X * 4.0));
                     Cy : constant Integer := Integer (Float'Rounding (T.Stand.Y * 4.0));
                     Z  : constant Natural := Zone_Of_Block (Cx, Cy);
                     Zs : constant Natural := (if Z in 1 .. N_Zones and then Zones (Z).Kind = Stockpile_Zone then Z else 0);
                  begin
                     if Reached_Stand and then T.Stand.Z >= 0.0
                       and then Bed_Fits (Cx, Cy, T.Stand_X, Zs, B (T.Stand.Z) - 1, Row)
                     then
                        C.P := (Float (Cx) * 0.25, Float (Cy) * 0.25, Float (Row + 1) * 0.25);
                        C.X := T.Stand_X;
                        C.Turn := T.Stand_Turn;
                        Lay_Bed (C.P, C.X, Lay => True);
                        C.Set := True;
                        C.Towed := False;
                        C.Bound := False;
                        C.By := 0;
                     else
                        Set_Cart_Down (C.P, T.Cart, Only_Here => not Reached_Stand);
                        if C.Towed then
                           --  Nowhere to park. Keep the leader, horse and
                           --  load together. Try the route again first.
                           M.Route := (others => <>);
                           M.Check_Tick := Tick_N + 2 * Tick_Hz;
                           return;
                        end if;
                     end if;
                     C.From := C.P;
                  end;
               end if;
               if T.Horse in 1 .. N_Horses then
                  Horses (T.Horse).Cart := 0;
               end if;
               T.Cart := 0;
            end Set_Down;

            --  It has brought its horse as far as it goes: the horse left standing, and it on to its place.
            procedure Leave_Horse (Cut_Off : Boolean := False) is
            begin
               T.Leader := 0;
               On_Foot (T.Home, Stay_If_Blocked => Cut_Off);
            end Leave_Horse;

            procedure Stop_Short is
            begin
               Set_Down (Reached_Stand => False);
               if T.Cart = 0 then
                  Leave_Horse (Cut_Off => True);
               end if;
            end Stop_Short;

            --  A horse led to the stable (the spec, "The horses in it"): leg 11 to stand before it, 12 with it
            --  into the pen; where it cannot go on, the horse is left where it is and it goes back to its work.
            procedure Stable_Trip is
               procedure Done is
               begin
                  T.Leader := 0;
                  M.State := Idle;
                  M.Route.N := 0;
                  M.Wait := 1.0;
               end Done;
            begin
               if T.Horse not in 1 .. N_Horses then
                  Done;
                  return;
               end if;
               Keep_Route_Good (M, Ok);
               if not Ok then
                  Remember_Failure (M, Lead_Fail (T.Horse), Seconds => 300);
                  Done;
                  return;
               end if;
               M.Spot := M.Pos + (0.0, 0.0, 0.8);
               if not Walk_On (M, 0.0, (if T.Leg = 11 then 1.0 else Scale)) then
                  return;
               end if;
               if T.Leg = 11 then
                  --  before it: it turns to its leader and is taken by the halter; the way it is led begins a
                  --  metre behind its middle, through it, to its leader
                  declare
                     H  : Horse_Rec renames Horses (T.Horse);
                     Dx : constant Float := M.Pos.X - H.P.X;
                     Dy : constant Float := M.Pos.Y - H.P.Y;
                     L  : constant Float := Float'Max (0.01, Sqrt (Dx * Dx + Dy * Dy));
                     From : constant Vec3 := (H.P.X - Dx / L, H.P.Y - Dy / L, H.P.Z);
                     Span : constant Float := L + 1.0;
                     N    : constant Positive := Positive'Min (Crumb_Most, Natural (Float'Floor (Span / Crumb_M)) + 1);
                  begin
                     H.Turn := Arctan (Dy, Dx);
                     T.N := N;
                     for J in 1 .. N loop
                        declare
                           F : constant Float := Float (J - 1) / Float (N - 1);
                        begin
                           T.Crumbs (J) := From + (M.Pos - From) * F;
                        end;
                     end loop;
                  end;
                  T.Leg := 12;
                  declare
                     Goal : constant Vec3 := Lead_To (T.Home, M.Pos);
                  begin
                     M.Goal := Goal;
                     Ok := Route_To (M, Goal);
                  end;
                  if not Ok then
                     Remember_Failure (M, Lead_Fail (T.Horse), Seconds => 300);
                     Done;
                  end if;
               else
                  Done;                                 --  (in the pen: the horse left there)
               end if;
            end Stable_Trip;
         begin
            if T.Leg >= 21 then
               Step_Cart_Trip (I, K);                --  (a cart drawn into the stable)
               return;
            elsif T.Leg >= 11 then
               Stable_Trip;
               return;
            end if;
            --  A failed route and its check tick survive even in the
            --  older arrivals that do not save Replan. A successful
            --  route can also be empty while the stand is occupied.
            if T.Cart > 0 and then M.Route.Result = Castle.Nav.None and then M.Route.N = 0 then
               if Tick_N < M.Check_Tick then
                  return;
               end if;
               M.Replan := True;
            end if;
            Keep_Route_Good (M, Ok);
            if not Ok then
               Stop_Short;
               return;
            end if;
            M.Spot := M.Pos + (0.0, 0.0, 0.8);
            if not Walk_On (M, 0.0, Scale) then
               return;
            end if;
            case T.Leg is
               when 1 =>
                  --  behind where the cart is to stand: on along its line
                  T.Leg := 2;
                  M.Goal := T.Ahead;
                  if not Route_To (M, T.Ahead) then
                     Stop_Short;
                  end if;
               when 2 =>
                  --  the cart where it is to stand: set down (its place free of anyone standing on it, or a
                  --  few seconds waited for it), and the horse led on out of its shafts
                  declare
                     Row : Integer;
                     Free : constant Boolean :=
                       T.Stand.Z < 0.0
                       or else Bed_Fits (Integer (Float'Rounding (T.Stand.X * 4.0)), Integer (Float'Rounding (T.Stand.Y * 4.0)),
                                         T.Stand_X, 0, B (T.Stand.Z) - 1, Row)
                       or else T.Hold >= 8.0;
                  begin
                     if not Free then
                        T.Hold := T.Hold + Tick_S;
                        M.Route.N := 0;              --  (stands where it is: Walk says it is there)
                        return;
                     end if;
                  end;
                  Set_Down (Reached_Stand => True);
                  T.Leg := 3;
                  M.Goal := T.Out_P;
                  if Flat_Dist (T.Out_P, M.Pos) < 0.3 or else not Route_To (M, T.Out_P) then
                     Leave_Horse;
                  end if;
               when others =>
                  Leave_Horse;
            end case;
         end;
         return;
      end if;
   end loop;
   --  (a leader with no train: on to its place)
   On_Foot (M.Goal);
end Step_Arrival;
