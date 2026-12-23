--  A hanging cluster, with a few scouts circling the branch.
separate (Castle.Props)
procedure Put_Swarm (Branch : Vec3; Seconds : Float) is
   Scouts : Castle.Figures.Placements (1 .. 9);
   --  Apiaries.Branch hangs 37 cm south of the trunk. Keep the
   --  underside clear so the inverted skep can come up under the bees.
   Fork : constant Vec3 := (0.05, 0.16, 0.13);
   Hook : constant Vec3 := (0.0, -0.02, 0.055);
   function Twig (A, B : Vec3; Width : Float) return Frame is
      Along : constant Vec3 := Normalize (B - A);
      Side  : constant Vec3 := Normalize (Cross (Along, (0.0, 0.0, 1.0)));
   begin
      --  Overlap at the elbows. Reuse the hive stand's wood skin.
      return (Side * (Width / (4.0 * Px)), B - A + Along * 0.016,
              Cross (Side, Along) * (Width / (2.0 * Px)), Branch + (A + B) * 0.5);
   end Twig;
begin
   Castle.Figures.Add_Rigid
     (Bee_Look (Hive_Wood),
      [Twig ((0.0, 0.38, 0.19), Fork, 0.062), Twig (Fork, Hook, 0.045),
       Twig (Hook, (0.13, -0.10, 0.10), 0.023), Twig (Fork, (-0.14, 0.09, 0.20), 0.025)]);
   Put (Bee_Look (Swarm_Cluster), Branch, 0.0);
   for J in Scouts'Range loop
      declare
         A : constant Float := Float (J) * 2.40 + Seconds * (2.3 + 0.28 * Float (J));
         X : constant Vec3 := (Cos (A), Sin (A), 0.0);
         Y : constant Vec3 := (-X.Y, X.X, 0.0);
      begin
         Scouts (J) :=
           (Y, X * (-1.0), (0.0, 0.0, 1.0),
            Branch + X * (0.14 + 0.03 * Float (J mod 4)) + (0.0, 0.0, 0.14 * Sin (A * 1.56) - 0.06));
      end;
   end loop;
   Castle.Figures.Add_Rigid (Bee_Look (Flying_Bee), Scouts);
end Put_Swarm;
