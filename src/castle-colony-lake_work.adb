--  A surveyed lot owns one cast and one set of five hooks. Keep the
--  approach on held ground, independent of the camera and the viewer.
separate (Castle.Colony)
package body Lake_Work is
   package Shore renames Fisheries.Shore;
   use type Shore.Verdict;
   use type AG.Step;

   function In_Use return Boolean is
     ((for some R of Poles => R.Lake > 0 or else R.Doing = AG.To_Lake)
      or else (for some H in 1 .. N_Houses => Houses (H).Hooked > 0));

   --  Shared stock for both kinds of shore. A porter out for
   --  fish has no stock of their own until pickup. A fallen pole
   --  keeps the unplaced part of its catch until recovery.
   function Supply return Natural is
      N : Natural := Have (Fish) + Lake_Collections.Loose;
   begin
      for J in 1 .. N_Carts loop
         N := N + Carts (J).Load (Fish);
      end loop;
      for H in 1 .. N_Houses loop
         N := N + Houses (H).Hooked;
      end loop;
      for R of Poles loop
         if R.Lake /= 0 and then R.Doing in AG.Dropped .. AG.Picking_Up then
            N := N + Remaining (R);
         end if;
      end loop;
      return N;
   end Supply;

   function Wanted (Due : Natural) return Boolean is
      --  Use two full lake catches as the kitchen buffer, just as a
      --  stream order fills two smaller loads. A higher reserve or
      --  an active shortage can ask for more. Count a porter going
      --  to the hut once, in the rack stock until actual pickup.
      Goal : constant Natural := Natural'Max
        (Reserves (Fish), (if Chain_On and then Food_Asking then Cell_Limit (Fish) else 2 * Castle.Recipes.Lake_Catch));
   begin
      return Supply + Due < Goal and then Room_To_Set_Out (Fish);
   end Wanted;

   function Open (H : Positive) return Boolean is
     (Lake_Posts.Ready (H) and then Houses (H).Hooked = 0
      and then (for all R of Poles => R.Lake /= Houses (H).Zone));

   --  Recheck the original frontage, landing, feet and water. The
   --  casting place cannot migrate to a nearby unapproved bank.
   function At_Lake (R : AG.Loan) return Boolean is
     (Hut_Zone (R.Lake) and then Shore.Confirm (River_Map, Zones (R.Lake).Shore,
                                              Own_Region, Built => True) = Shore.Suitable);

   function Remaining (R : AG.Loan) return Natural is
      H : constant Natural := Fisheries.Hut_At (R.Lake);
   begin
      return Castle.Recipes.Lake_Catch - Houses (H).Hooked;
   end Remaining;

   --  The member record is saved separately from the pole. A load
   --  cannot move the line to a different landing, stand or hook.
   function In_Place (H : Positive; R : AG.Loan) return Boolean is
      package FH renames Castle.Fisher_Huts;
      S : Shore.Site renames Zones (R.Lake).Shore;
   begin
      if R.Hand = 0 then
         return R.Doing = AG.Dropped;
      end if;
      declare
         M : Member renames Band (R.Hand);
      begin
         case R.Doing is
            when AG.To_Lake | AG.To_Door =>
               return M.Spot = S.Landing;
            when AG.To_Bank =>
               return M.Spot = S.Stand.Target;
            when AG.Casting | AG.Watching | AG.Landing =>
               return M.Spot = S.Stand.Target and then M.Pos = S.Stand.Feet;
            when AG.To_Hooks | AG.Hanging =>
               declare
                  P : constant FH.Plan := Fisheries.Layout (H);
                  N : constant Positive := Houses (H).Hooked + 1;
                  Feet : constant Vec3 := FH.At_Rail (P, N);
               begin
                  return M.Use_For = For_Store and then
                    (if R.Doing = AG.To_Hooks then M.Spot = Feet
                     else M.Spot = FH.Hook (P, N) and then Flat_Dist (M.Pos, Feet) <= 0.08
                       and then M.Pos.Z = Feet.Z);
               end;
            when others =>
               return True;
         end case;
      end;
   end In_Place;

   function Checked (R : AG.Loan) return Boolean is
      H : constant Natural := Fisheries.Hut_At (R.Lake);
   begin
      if H = 0 or else not Fisheries.Has_Rack (H) or else not Houses (H).Built
        or else Houses (H).Raze or else Houses (H).Hooked >= Castle.Recipes.Lake_Catch
        or else not In_Place (H, R)
      then
         return False;
      elsif AG.Seeking (R.Doing) then
         return Lake_Posts.Ready (H) and then Houses (H).Fisher = R.Hand and then Houses (H).Hooked = 0;
      end if;
      return AG.On_Line (R) and then (R.Doing not in AG.Landing | AG.To_Door or else Houses (H).Hooked = 0);
   end Checked;

   function Valid (H : Positive) return Boolean is
      Hut : House_Rec renames Houses (H);
   begin
      return (Hut.Hooked = 0 and then Hut.Catch_Tick = 0)
        or else (Hut.Hooked in 1 .. Castle.Recipes.Lake_Catch
                 and then Hut.Catch_Tick in 1 .. Tick_N
                 and then Hut.Built and then Hut.Smoking_Rack and then not Hut.Raze);
   end Valid;

   procedure Follow (M : in out Member; Goal : Vec3) is
   begin
      M.Work := 0.0;
      M.Leg := 1;
      M.Along := 0.0;
      M.Check_Tick := Tick_N + Tick_Hz / 2;
      M.Goal := Goal;
      M.Spot := Goal;
      M.Replan := False;
   end Follow;

   function Set_Out (M : in out Member; Z : Positive) return Boolean is
      S : Shore.Site renames Zones (Z).Shore;
      Home : Castle.Nav.Route;
      Result : Shore.Verdict;
   begin
      Shore.Village_Access (River_Map, S, M.Pos, Own_Region, M.Route, Home, Result, Built => True);
      if Result /= Shore.Suitable then
         return False;
      end if;
      Follow (M, S.Landing);
      return True;
   end Set_Out;

   function By_Water (M : in out Member; R : in out AG.Loan) return Boolean is
      S : Shore.Site renames Zones (R.Lake).Shore;
      Back : Castle.Nav.Route;
      Result : Shore.Verdict;
   begin
      if M.Pos /= S.Landing then
         return False;
      end if;
      Shore.Approach (River_Map, S, Own_Region, M.Route, Back, Result, Built => True);
      if Result /= Shore.Suitable then
         return False;
      end if;
      Follow (M, S.Stand.Feet);
      M.Spot := S.Stand.Target;
      R.Doing := AG.To_Bank;
      return True;
   end By_Water;

   function At_Door (M : in out Member; R : in out AG.Loan) return Boolean is
      S : Shore.Site renames Zones (R.Lake).Shore;
      Outbound : Castle.Nav.Route;
      Result : Shore.Verdict;
   begin
      if M.Pos /= S.Stand.Feet then
         return False;
      end if;
      Shore.Approach (River_Map, S, Own_Region, Outbound, M.Route, Result, Built => True);
      if Result /= Shore.Suitable then
         return False;
      end if;
      Follow (M, S.Landing);
      R.Doing := AG.To_Door;
      return True;
   end At_Door;
end Lake_Work;
