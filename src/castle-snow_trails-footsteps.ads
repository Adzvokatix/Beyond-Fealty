--  Observe the fixed simulation steps. Call only from the game thread.
package Castle.Snow_Trails.Footsteps is
   procedure Restart;
   procedure Set_Snow (Depths : Castle.Climate.Level_Depths);
   procedure Step;
end Castle.Snow_Trails.Footsteps;
