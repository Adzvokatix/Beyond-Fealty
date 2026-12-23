separate (Castle.Colony)
procedure Keep_Route_Good (M : in out Member; Ok : out Boolean;
                           Avoid, Also_Avoid, Third_Avoid : Castle.Nav.Footprint := Castle.Nav.No_Footprint;
                           Obstacles : Castle.Nav.Footprints := []) is
   procedure Repair is
      Goal : constant Vec3 := M.Goal;
   begin
      Ok := Route_To (M, Goal, Near_Of (M), Avoid => Avoid, Also_Avoid => Also_Avoid, Third_Avoid => Third_Avoid,
                      Obstacles => Obstacles)
        and then (M.State /= To_Site or else M.Site_Patch = 0 or else Patch_Has_Exit (M));
   end Repair;
begin
   Ok := True;
   if M.Replan then
      M.Replan := False;
      Repair;
      return;
   end if;
   if Tick_N >= M.Check_Tick and then M.Route.N >= 2 then
      M.Check_Tick := Tick_N + Tick_Hz / 2;
      if Castle.Nav.Changed (M.Route) then
         if M.Route.Result = Castle.Nav.Found and then Castle.Nav.Still_Good (M.Route, M.Leg) then
            Castle.Nav.Restamp (M.Route);
         else
            Repair;
         end if;
      end if;
   end if;
end Keep_Route_Good;
