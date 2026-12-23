separate (Castle_Game)
procedure Show_Fishing is
   package F renames Castle.Colony.Fishing;
   package B renames Castle.Fishing_Banks;
   package M renames Castle.Marks;
   use type B.Finding;
   use type Castle.Pick.Thing_Kind;
   T : constant Castle.Pick.Thing := (if Castle.HUD.Menu_Open then Castle.HUD.Menu_On else Under);
   Aiming : constant Boolean := T.Kind in Castle.Pick.A_Block | Castle.Pick.Nothing and then T.Ground.Found
     and then (Castle.HUD.Menu_Open or else (Tools.Mode = Castle.HUD.Look and then not Castle.UI.Wants_Mouse));
   X : constant Float := (if Aiming then (Float (T.Ground.X) + 0.5) * 0.25 else 0.0);
   Y : constant Float := (if Aiming then (Float (T.Ground.Y) + 0.5) * 0.25 else 0.0);
   Pointed : constant Natural := (if Aiming then F.At_Bank (X, Y) else 0);
   Zones : constant Boolean := Castle.HUD.Zones_Shown (Tools);
   Amber : constant M.Colour := (1.0, 0.79, 0.36, 0.95);
   Aqua : constant M.Colour := (0.28, 0.92, 0.97, 0.94);

   procedure Show (P : B.Spot; C : M.Colour) is
      From : constant Vec3 := P.Feet + (0.0, 0.0, 0.07);
      To : constant Vec3 := P.Target + (0.0, 0.0, 0.07);
      D : constant Vec3 := Normalize ((To.X - From.X, To.Y - From.Y, 0.0));
      Across : constant Vec3 := (-D.Y, D.X, 0.0);
   begin
      M.Strip (From - Across * 0.30, From + Across * 0.30, 0.15, C);
      M.Strip (From, To, 0.065, C);
      for Side in -1 .. 1 loop
         if Side /= 0 then
            M.Strip (To - D * 0.32 + Across * (0.18 * Float (Side)), To, 0.08, C);
         end if;
      end loop;
   end Show;
begin
   if Zones or else Pointed > 0 then
      for Id in F.Ground_Id loop
         if Zones or else Id = Pointed then
            declare
               G : constant Castle.Fishing_Grounds.Ground := F.Marked (Id);
            begin
               for Rod in 1 .. G.Count loop
                  Show (G.Rods (Rod), (if F.Confirm (Id, Rod) /= B.Ready then Castle.Zone_Marks.Refused_C
                                       elsif Pointed = Id then Amber else Aqua));
               end loop;
            end;
         end if;
      end loop;
   end if;
   if Aiming and then Pointed = 0 and then (Castle.HUD.Menu_Open or else Tools.Designating) then
      declare
         Proposed : constant B.Bank := F.Survey (X, Y);
      begin
         for J in 1 .. Proposed.Count loop
            Show (Proposed.Rods (J), Amber);
         end loop;
      end;
   end if;
end Show_Fishing;
