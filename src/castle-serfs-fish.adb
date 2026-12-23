--  Keep the walker's feet, stride and hand swing. Only the last
--  reach goes to a fixed point on the rack, water or store.
separate (Castle.Serfs)
procedure Fish (S : in out Serf) is
   V : Rod_Visit renames S.Rod;
   P : Pose renames S.P;
   Dom : constant Side := S.G.Hand;
   Off : constant Side := Other (Dom);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   Fw : constant Vec3 := (Cos (P.Heading), Sin (P.Heading), 0.0);
   Rt : constant Vec3 := Cross (Fw, Up);
   Outward : constant Vec3 := Rt * Out_Of (Dom);
   function Ease (T, A, B : Float) return Float is (Smooth (Clamp ((T - A) / (B - A), 0.0, 1.0)));
   function Mix (A, B : Vec3; U : Float) return Vec3 is (A + (B - A) * U);
   function Carry (Sd : Side) return Vec3 is
     (P.Pelvis + Rt * (Out_Of (Sd) * 0.305)
      + Fw * (if Sd = Dom then 0.14 + 0.07 * P.Swing (Sd) else 0.06 + 0.23 * P.Swing (Sd))
      + Up * (if Sd = Dom then 0.045 else -0.04));

   procedure Recover is
      Grip : constant Vec3 := FT.Rack_Grip (V.Rack, V.Which);
      Reach : constant Float := Ease (Taking (V), 0.0, Rod_Grip);
      Lift : constant Float := Ease (Taken (V), 0.0, 0.36);
      Low : constant Float := Reach * (1.0 - Lift);
      Leave : constant Float := Ease (Taken (V), 0.76, 1.0);
      --  Raise the pole ahead of the knees before turning.
      High : constant Vec3 := P.Pelvis + Outward * 0.28 + Fw * 0.42 + Up * 0.32;
   begin
      P.Pelvis.Z := P.Pelvis.Z + (S.Target.Z + S.R.Hip * 0.38 - P.Pelvis.Z) * Low;
      P.Lean := P.Lean + (0.95 - P.Lean) * Low;
      P.Bend := P.Bend + (0.22 - P.Bend) * Low;
      P.Twist := Out_Of (Dom) * 0.18 * Low;
      P.Knee_Out := 0.85 * Low;
      P.Look_Pitch := 0.18 + 0.19 * Low;
      P.Hand (Dom) := Mix (P.Hand (Dom), Mix (Grip, High, Lift), Reach * (1.0 - Leave));
      P.Hand (Off) := Mix (P.Hand (Off), P.Pelvis + Fw * 0.23 - Outward * 0.30 + Up * 0.10, Low);
   end Recover;
begin
   P.At_Palm := True;
   P.Reach := [others => True];
   P.Grip := [others => 0.0];
   for Sd in Side loop
      P.Hand (Sd) := Carry (Sd);
      P.Pole_At (Sd) := Rt * (Out_Of (Sd) * 0.7) - Up - Fw * 0.55;
   end loop;
   if V.Action /= Carry_Rod then
      P.Look_Yaw := 0.0;
      P.Look_Pitch := 0.18;
      P.Twist := 0.0;
   end if;
   case V.Action is
      when Take_Rod | Return_Rod =>
         if FT.On_Floor (V.Rack) then
            Recover;
            if V.Lake > 0 then
               P.Hand (Off) := Mix (P.Hand (Off), V.Target + Up * 0.12 - Outward * 0.12,
                                    Ease (Taking (V), 0.0, Rod_Grip) - Ease (Taken (V), 0.0, 0.42));
               FT.Reach_Lake_Line (S.R, P, Dom = Right, 0.64 + 0.36 * Ease (Taken (V), 0.09, 0.65));
            end if;
            return;
         end if;
         declare
            Reach : constant Float := Ease (Taking (V), 0.0, Rod_Grip);
            Lift : constant Float := Ease (Taken (V), 0.0, 0.35);
            Leave : constant Float := Ease (Taken (V), 0.42, 0.76);
            Grip : constant Vec3 := FT.Rack_Grip (V.Rack, V.Which);
            --  Once past the neighbouring rod, take it wide of the
            --  cheek and shoulder while pivoting under the grip.
            Aside : constant Vec3 := V.Rack.X * (Out_Of (Dom) * 0.11) + Outward * 0.025;
            Clear : constant Vec3 := Grip + (Up * 0.085 - V.Rack.Y * 0.34) * Lift
              + Aside * Ease (Lift, 0.20, 0.72);
         begin
            P.Lean := 0.07 * Reach * (1.0 - Lift);
            P.Look_Pitch := 0.23 * Reach * (1.0 - Leave);
            P.Hand (Dom) := Mix (Carry (Dom), Clear, Reach * (1.0 - Leave));
         end;
      when Cast_Line | Hold_Line | Retrieve_Line =>
         declare
            Lift : constant Float := Ease (Cast (V), 0.0, 0.35);
            --  Match the swept hand position in Fishing_Banks.
            Face : constant Float := Heading_Of (V.Target - S.Target, P.Heading);
            Forward : constant Vec3 := (Cos (Face), Sin (Face), 0.0);
            --  Keep the grip below the chin of a shorter angler.
            --  The two hands descend together inside the same sweep.
            Lower : constant Float := Clamp (1.65 - S.R.Height, 0.0, 0.25);
            Grip : constant Vec3 := S.Target + Forward * 0.20 + Up * (1.05 - Lower);
            Pull : constant Float :=
              (if V.Action = Retrieve_Line and then V.Has_Catch then
                 Ease (V.Phase, 0.06, 0.42) - Ease (V.Phase, 0.64, 1.0) else 0.0);
            Hook : constant Vec3 := S.Target + Forward * 0.42 - Outward * 0.15 + Up * (1.12 - Lower);
            Pole : FT.Rod_Pose;
         begin
            P.Lean := 0.07 * Lift + 0.14 * Pull;
            P.Look_Pitch := 0.30 * Cast (V) + 0.10 * Pull;
            P.Look_Yaw := Out_Of (Dom) * 0.18 * Pull;
            P.Hand (Dom) := Mix (Carry (Dom), Grip, Lift);
            Pole := FT.Fishing_Pose (P.Hand (Dom), V.Target, P.Heading, Cast (V));
            --  Steady the cane ahead of the grip until this hand
            --  needs to catch the incoming string.
            P.Hand (Off) := Mix (Carry (Off), Pole.Grip + (Pole.Tip - Pole.Butt) * (0.14 / FT.Rod_M), Lift);
            P.Hand (Off) := Mix (P.Hand (Off), Hook, Pull);
         end;
      when Give_Catch =>
         declare
            Offer : constant Float := Ease (V.Phase, 0.0, 0.58) - Ease (V.Phase, Catch_Transfer, 1.0);
         begin
            if V.Lake > 0 then
               FT.Reach_Lake_Line (S.R, P, Dom = Right);
               P.Lean := 0.20 * Offer;
               P.Look_Pitch := 0.12 * Offer;
               --  Lead the elbow out on the free side while the
               --  hand rises to the iron, then tuck it back.
               P.Pole_At (Off) := Mix (P.Pole_At (Off), Outward * (-1.1) - Up * 1.35 - Fw * 0.25, Offer);
               P.Hand (Off) := Mix (P.Hand (Off), V.Target - Fw * 0.12 - Outward * 0.135 + Up * 0.045, Offer);
            else
               P.Lean := 0.22 * Offer;
               P.Look_Pitch := 0.27 * Offer;
               P.Hand (Off) := Mix (Carry (Off), V.Target, Offer);
            end if;
         end;
      when No_Fishing | Carry_Rod =>
         null;
   end case;
   if V.Rise > 0.0 then
      P.Hand (Dom) := FT.Carry_Grip (P.Hand (Dom), S.Target.Z, V.Rise);
   end if;
   if V.Lake > 0 and then V.Action in Retrieve_Line | Carry_Rod then
      FT.Reach_Lake_Line (S.R, P, Dom = Right, (if V.Action = Retrieve_Line then V.Phase else 1.0));
   end if;
end Fish;
