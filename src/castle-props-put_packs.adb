separate (Castle.Props)
procedure Put_Packs (Ground : Vec3; Turn : Float; Baggage, Cask : Boolean;
                    Left : Castle.Caravan.Stacks := Castle.Caravan.Full_Rack; Secured : Boolean := True;
                    Cargo : Castle.Caravan.Rack_Cargo := [others => True]) is
   use Castle.Caravan;
   Pi : constant := Ada.Numerics.Pi;
   Along : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
   Across : constant Vec3 := (-Sin (Turn), Cos (Turn), 0.0);
   function P (X, Y, Z : Float) return Vec3 is
     (Ground + Along * X + Across * Y + (0.0, 0.0, Cart_Bed_M + Z));
   procedure Lash (X : Float; Z : Float) is
      A : constant Vec3 := P (X, -0.56, 0.37);
      B : constant Vec3 := P (X - 0.08, -0.41, Z);
      C : constant Vec3 := P (X + 0.10, 0.41, Z);
      D : constant Vec3 := P (X, 0.56, 0.37);
   begin
      Put_Stretched (Lead_Rope, A, B);
      Put_Stretched (Lead_Rope, B, C);
      Put_Stretched (Lead_Rope, C, D);
   end Lash;

   --  Taut rope from point to point, each given over the middle of the bed.
   type Route is array (Positive range <>) of Vec3;
   procedure Run (R : Route) is
   begin
      for J in R'First .. R'Last - 1 loop
         Put_Stretched (Lead_Rope, P (R (J).X, R (J).Y, R (J).Z), P (R (J + 1).X, R (J + 1).Y, R (J + 1).Z));
      end loop;
   end Run;

   --  The rack's timber lies against the +Y board with the pails on it.
   --  The spares ride in the chest beside the other board. Draw every
   --  piece where its carrier will take hold of it.
   procedure Put_Kit is
      Timber : constant Boolean := (for some K in Pail_1 .. Lower_Sill => Cargo (K));
      Spares : constant Boolean := (for some K in Roll_1 .. Spoon_Bundle => Cargo (K));
      Shut : constant Boolean := Spares and then (Secured or else Timber);
   begin
      for K in Pail_1 .. Lower_Sill loop
         if Cargo (K) then
            Put_Rack_Load (Rack_At (Ground, Turn, K), Turn, K);
         end if;
      end loop;
      if Shut then
         Put (Packs (Chest_Lid), P (0.24, -0.22, 0.0), Turn);
         Put (Packs (Bolt), P (0.175, -0.21, 0.59), Turn);
      elsif Spares then
         Put (Road_Look (Open_Chest), P (0.24, -0.22, 0.0), Turn);
      end if;
      if not Secured then
         return;
      end if;

      if Cask then
         Put (Barrel (False), P (-0.64, -0.205, 0.0), Turn);
      end if;
      --  A cooking pot slung by its bail outside the board, between the
      --  wheels. Its ropes come over the top edge.
      Put (Pot (False), P (0.0, -0.74, -0.20), Turn);
      Run ([(-0.15, -0.495, 0.295), (-0.15, -0.565, 0.295), (0.0, -0.74, 0.15)]);
      Run ([(0.15, -0.495, 0.295), (0.15, -0.565, 0.295), (0.0, -0.74, 0.15)]);
      if Shut then
         --  From board to board over the roll on the chest. Both ropes
         --  pass through the gaps between the pails.
         for J in 0 .. 1 loop
            declare
               X : constant Float := 0.025 + 0.30 * Float (J);
            begin
               Run ([(X, -0.565, 0.05), (X, -0.565, 0.295), (X, -0.410, 0.866), (X, -0.372, 0.932),
                     (X, -0.2675, 0.975), (X, -0.1525, 0.975), (X, -0.046, 0.930), (X, 0.565, 0.295),
                     (X, 0.565, 0.05)]);
            end;
         end loop;
      end if;
      if (for all K in Pail_1 .. Outer_Posts => Cargo (K)) then
         --  Down over the four bails, from the front board to the timber.
         Run ([(1.06, 0.33, 0.05), (1.06, 0.33, 0.295), (0.8825, 0.33, 0.5975), (-0.2325, 0.33, 0.5975),
               (-0.325, 0.33, 0.22)]);
      end if;
   end Put_Kit;
begin
   if not Packs_Made then
      Make_Packs;
   end if;
   if Baggage then
      Put (Packs (Rack), P (0.0, -0.53, 0.0), Turn);
      Put (Packs (Rack), P (0.0, 0.53, 0.0), Turn + Pi);
      for Kind in Camp_Load loop
         for Slot in 1 .. Left (Kind) loop
            Put_Pack (Packed_At (Ground, Turn, Kind, Slot), Packed_Turn (Turn, Kind, Slot), Kind);
         end loop;
      end loop;
      if Left = Full_Rack and then Secured then
         Lash (-0.76, 1.09);
         Lash (0.76, 1.09);
         Lash (0.0, 1.44);
      end if;
   else
      Put_Kit;
   end if;
end Put_Packs;
