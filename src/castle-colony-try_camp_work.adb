separate (Castle.Colony)
function Try_Camp_Work (I, P : Positive) return Boolean is
   M : Member renames Band (I);
   H : Natural;
   Target : Vec3;
   Duty : Duty_Kind;

   --  Price the first walk, including a trip to exchange tools. Only
   --  the winner spends a route search or claims a place at the rack.
   function Seconds (To : Vec3; With_Kit : Duty_Kind) return Float is
      D : constant Float :=
        (if For_Duty (M.Job, With_Kit) = M.Gear then Flat_Dist (M.Pos, To)
         else Flat_Dist (M.Pos, Kit_Rack) + Flat_Dist (Kit_Rack, To));
   begin
      return D / (M.Speed * Vigour (M) * Pace_Now);
   end Seconds;

   function Fit (S : Skill_Kind) return Float is
     (if not Skills_On then 1.0
      else (Novice_Rate + (Master_Rate - Novice_Rate) * Skill_Of (I, S)) * (0.5 + 0.5 * M.Apt (S)));

   function Fetch (K : Item_Kind) return Boolean is
      C : Natural;
   begin
      if House_Short (H, K) = 0 or else Free_For_Building (K) = 0 then
         return False;
      end if;
      C := Take_From (I, K, For_House);
      if C = 0 then
         return False;
      end if;
      Target := Cells (C).Centre;
      return True;
   end Fetch;

   function Ready return Boolean is
      S : House_Rec renames Houses (H);
   begin
      Target := Drop_At (H);
      if not S.Pad_Done then
         --  Do not skip clearing a standing tree while logs are down.
         for K in 1 .. N_Trees loop
            declare
               T : Tree_Rec renames Trees (K);
            begin
               if not T.Down and then In_Site (S.F, H_U (S.F, T.Info.Bx, T.Info.By), H_V (S.F, T.Info.Bx, T.Info.By)) then
                  return False;
               end if;
            end;
         end loop;
         declare
            Dig, Wall : Site_Flags;
            Sum : Site_Sums;
            Left : Natural;
            V : Ground_Offer;
         begin
            Site_Patches (H, Dig, Wall, Sum, Left);
            V := Ground_Target (I, H, Dig, Wall, Sum);
            if V.Patch /= 0 then
               Target := V.Centre;
               Duty := (if Dig (V.Patch) and then Site_Tools and then not Far_Bank (H, V.Patch)
                        then Level_Ground else Hands_Free);
               return True;
            end if;
            Duty := Hands_Free;
            return V.Needs_Stone and then Fetch (Stone);
         end;
      end if;

      if not M.Gear (EQ.Builders_Roll) and then not Available (EQ.Builders_Roll) then
         return False;
      end if;
      Duty := Join_Timber;
      Blueprint_Of (H);
      if S.Placed >= BP_N then
         return False;
      end if;
      declare
         K : constant Item_Kind := Kind_Of (BP (S.Placed + 1));
      begin
         return K = Nothing or else S.Lying (K) > 0 or else Fetch (K);
      end;
   end Ready;
begin
   if not May_Hold (I, Builder) then
      return False;
   end if;
   H := House_Offer (I);
   if H = 0 or else not Houses (H).F.Lumber_Camp or else Houses (H).Raze
     or else Failed (M, Site_Fail + H) or else not Ready
   then
      return False;
   end if;

   declare
      --  A day of fuel and the hearth come first. The wider demand
      --  includes building orders, reserves and seasonal fuel. A trunk
      --  lying in the wood cannot pay for any of them yet.
      Target_Logs : constant Positive := Positive'Max (1, Kind_Level (Wood, Ask_Until_Days));
      In_Store : constant Natural := Free_Stock (Wood);
      Missing : constant Float := 1.0 - Float (Natural'Min (Target_Logs, In_Store)) / Float (Target_Logs);
      Carry : constant Duty_Kind := (if M.Gear (EQ.Axe) then Cut_Wood else Hands_Free);
      V : Camp_Choice renames Choices (I);
   begin
      V.Serial := V.Serial + 1;
      V.House := H;
      V.Pile := P;
      V.Build := (Urgency => 1.0 + 0.4 * Float (Natural'Min (Homeless, 2)),
                  Fit => Fit (Trade_Skill (Builder)), Seconds => Seconds (Target, Duty),
                  Habit => (if M.Site = H and then M.Duty in Join_Timber | Level_Ground then 0.1 else 0.0));
      V.Haul := (Urgency => 1.0 + Missing + (if In_Store < Kept_For_Camp (Wood) then 1.0 else 0.0),
                 Fit => Fit (Portering), Seconds => Seconds (Piles (P).Centre, Carry),
                 Habit => (if M.Duty = Cut_Wood then 0.1 else 0.0));
      V.Chose_House := M.Build_First or else (M.After_Rack = Resume_Trade and then M.Duty = Duty)
        or else Work_Score (V.Build) > Work_Score (V.Haul);
      V.Routed := V.Chose_House and then Think_House (I, Offer => H);
      return V.Routed;
   end;
end Try_Camp_Work;
