separate (Castle.Colony)
procedure Step_Trains is
begin
   for K in Trains'Range loop
      declare
         T : Train_Rec renames Trains (K);
      begin
         --  (its leader dead or gone to something else: the cart set down where it is, or near, its horse
         --  out of the shafts and left there)
         if T.Leader in 1 .. N_Members
           and then (Band (T.Leader).Is_Dead
                     or else (Band (T.Leader).State /= Leading
                              and then not (Band (T.Leader).State = Eating and then At_Camp_Meal (T))))
         then
            if Loan.Slot = K then
               Early_Hauls.Leave_Team;
            elsif T.Cart in 1 .. N_Carts and then Carts (T.Cart).Towed then
               Set_Cart_Down (Carts (T.Cart).P, T.Cart);
            end if;
            if T.Cart in 1 .. N_Carts and then T.Leg >= 21 then
               Carts (T.Cart).Bound := False;          --  (a cart being gone for, to draw it to the stable)
               Carts (T.Cart).By := 0;
            end if;
            if T.Horse in 1 .. N_Horses then
               Horses (T.Horse).Cart := 0;
            end if;
            T.Leader := 0;
            T.Cart := 0;
         end if;
         --  (its leader on its way to the horse, to lead it to the stable: not led yet, nothing moves; or
         --  backing it into a cart's shafts: Step_Cart_Trip moves it)
         --  (or loading or unloading the cart it stands in the shafts of, or turning it about where it stands:
         --  Step_Cart_Trip's legs 33, 36 and 37; or on a stockhand's round, going for a horse not led yet: 41, 43
         --  and 44; or turning horse and cart about by hand, but while it leads the horse round, 46: the cart
         --  stands, swung round by its shafts in 48, and the horse stands while its leader goes to the shafts and
         --  back, and is backed in, 45 and 47 to 50)
         if T.Leader in 1 .. N_Members and then T.Leg not in 11 | 21 | 24 | 33 | 36 | 37 | 41 | 43 | 44 | 45 | 47 .. 50 | 53 .. 54
           and then not Collecting_Crock (T)  --  keep the team's trail while the stockhand walks alone
         then
            declare
               L : Member renames Band (T.Leader);

               --  The point D metres back along the way its leader has walked, from where it is now
               --  (past the oldest crumb: straight on back the way the last two lay).
               function Back (D : Float) return Vec3 is
                  Left : Float := D;
                  From : Vec3 := L.Pos;
               begin
                  for J in reverse 1 .. T.N loop
                     declare
                        To  : constant Vec3 := T.Crumbs (J);
                        Seg : constant Float := Flat_Dist (From, To);
                     begin
                        if Seg >= Left and then Seg > 1.0E-6 then
                           return From + (To - From) * (Left / Seg);
                        end if;
                        Left := Left - Seg;
                        From := To;
                     end;
                  end loop;
                  if T.N >= 2 then
                     declare
                        A : constant Vec3 := T.Crumbs (2);
                        C : constant Vec3 := T.Crumbs (1);
                        S : constant Float := Flat_Dist (A, C);
                     begin
                        if S > 1.0E-6 then
                           return C + (C - A) * (Left / S);
                        end if;
                     end;
                  end if;
                  return From;
               end Back;
               function Heading (From, To : Vec3) return Float is
                 (if Flat_Dist (From, To) > 1.0E-4 then Arctan (To.Y - From.Y, To.X - From.X) else 0.0);
            begin
               --  a crumb where it has got to
               if T.N = 0 or else Flat_Dist (L.Pos, T.Crumbs (T.N)) >= Crumb_M then
                  if T.N = Crumb_Most then
                     T.Crumbs (1 .. Crumb_Most - 1) := T.Crumbs (2 .. Crumb_Most);
                  else
                     T.N := T.N + 1;
                  end if;
                  T.Crumbs (T.N) := L.Pos;
               end if;
               --  its horse
               if T.Horse in 1 .. N_Horses then
                  declare
                     H : Horse_Rec renames Horses (T.Horse);
                     Was : constant Vec3 := H.P;
                  begin
                     H.P := Back (Horse_Back_M);
                     if T.Leg >= 11 then                    --  (a trip after the arrival: a measure)
                        Led_Step_N := Float'Max (Led_Step_N, Flat_Dist (Was, H.P));
                     end if;
                     H.Turn := Heading (Back (Horse_Back_M + 0.6), Back (Horse_Back_M - 0.6));
                     --  (led round the cart out of its shafts, to turn about by hand: a measure, as a horse in them)
                     if T.Leg = 46
                       and then Over_Stable (H.P.X, H.P.Y, H.Turn, Horse_Half_L_M, Horse_Half_W_M, 3)
                     then
                        Bed_In_Pen_N := Bed_In_Pen_N + 1;
                     end if;
                  end;
               end if;
               --  and its cart, in the horse's shafts: its middle on the way, its shafts toward the horse (not while
               --  the horse is led round it out of them, 46)
               if T.Cart in 1 .. N_Carts and then Carts (T.Cart).Towed and then T.Leg /= 46 then
                  declare
                     C : Cart_Rec renames Carts (T.Cart);
                     Was : constant Vec3 := C.P;
                  begin
                     C.P := Back (Cart_Back_M);
                     if T.Leg >= 11 then
                        Led_Step_N := Float'Max (Led_Step_N, Flat_Dist (Was, C.P));
                     end if;
                     declare
                        Was_Turn : constant Float := C.Turn;
                        D        : Float;
                     begin
                        C.Turn := Heading (C.P, Back (Cart_Back_M - 1.4));
                        if T.Leg >= 21 then                --  (a trip after the arrival: a measure)
                           D := abs (C.Turn - Was_Turn);
                           if D > Ada.Numerics.Pi then
                              D := 2.0 * Ada.Numerics.Pi - D;
                           end if;
                           Tow_Turn_N := Float'Max (Tow_Turn_N, D * 180.0 / Ada.Numerics.Pi);
                        end if;
                     end;
                     C.X := Turn_Along_X (C.Turn);
                     if T.Leg >= 21 and then Stable_Part_At (C.P.X, C.P.Y) in Building | Pen then
                        Tow_In_Pen_N := Tow_In_Pen_N + 1;          --  (a measure: the spec, "Clear of the pen")
                     end if;
                     if T.Leg >= 21 then                           --  (a measure: the spec, "A cart keeps to a road")
                        Tow_N := Tow_N + 1;
                        if Strip_Or_Between (B (C.P.X), B (C.P.Y)) then
                           Tow_Road_N := Tow_Road_N + 1;
                        end if;
                     end if;
                     if T.Leg >= 21                                --  (a measure: the spec, "A cart's bed and its
                       and then (Over_Stable (C.P.X, C.P.Y, C.Turn, Bed_Half_L_M, Bed_Half_W_M, 5)   --  horse clear")
                                 or else (T.Horse in 1 .. N_Horses
                                          and then Over_Stable (Horses (T.Horse).P.X, Horses (T.Horse).P.Y,
                                                                Horses (T.Horse).Turn, Horse_Half_L_M,
                                                                Horse_Half_W_M, 3)))
                     then
                        Bed_In_Pen_N := Bed_In_Pen_N + 1;
                     end if;
                  end;
               end if;
            end;
         end if;
      end;
   end loop;
end Step_Trains;
