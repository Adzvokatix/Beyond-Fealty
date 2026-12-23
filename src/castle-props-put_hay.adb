separate (Castle.Props)
procedure Put_Hay (Base : Frame; Where : Hay_Place; Count : Positive) is
   use Castle.Colors;
   Up : constant Vec3 := Base.Z;
   Fresh : constant Boolean := Where = Windrow;
   In_Field : constant Boolean := Where in Windrow | Dry_Grass;

   function Tint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
      pragma Unreferenced (Wf, Hf);
      Light : constant Float := (if F = Pos_Z then 1.34 else 1.05) + H * 0.39;
   begin
      if not In_Field and then Box in 10 .. 11 then
         return Hex (Warm_Umber, Light);
      elsif Fresh then
         return Hex ((if Box mod 5 = 1 then Aspen_Green
                      elsif Box mod 7 = 0 then Thatch_Straw else Grass_Seed),
                     (0.69 + 0.032 * Float (Box mod 6)) * Light);
      end if;
      return Hex ((if (U + V + Box) mod 5 = 1 then Grass_Seed
                   elsif Box mod 3 = 0 then Thatch_Straw else Sand_Tan), Light * 0.92);
   end Tint;

   procedure Bundle (F : Frame) is
      K : constant Hay_Place := (if Where = Under_Cap then In_Store else Where);
   begin
      if not Hay_Made (K) then
         declare
            B : Box_Specs (1 .. 11);
         begin
            --  Stagger the broken ends of the stalks. A windrow
            --  keeps its loose ends until the dry grass is tied.
            for J in 0 .. 8 loop
               declare
                  Row : constant Natural := J / 3;
                  Offset : constant Float := Float (J mod 3 - 1) * (2.3 - 0.44 * Float (Row));
                  End_X : constant Float := Float ((J * 5 + J / 3) mod 4) * 0.46;
               begin
                  B (J + 1) := (Lo => (-8.45 + End_X, Offset - 1.4, 1.54 * Float (Row)),
                                Size => (16.8 - End_X * 1.45, 2.8, 2.0), Round => 0.6, others => <>);
               end;
            end loop;
            for J in 0 .. 1 loop
               B (10 + J) := (Lo => (-4.4 + Float (J) * 8.0, -3.80, 0.0),
                              Size => (0.70, 7.60, 5.25), Round => 0.33, others => <>);
            end loop;
            if In_Field then
               declare
                  Loose : Box_Specs (1 .. 27);
               begin
                  for J in 0 .. Loose'Length - 1 loop
                     declare
                        Tier : constant Natural := J / 9;
                        H : constant Float := Float (Tier);
                        Side : constant Float := Float (J mod 9 - 4) * (1.10 - 0.21 * H);
                        Start : constant Float := Float ((J * 3 + Tier) mod 7);
                        L : constant Float := Float ((J * 5 + Tier) mod 6);
                     begin
                        Loose (J + 1) :=
                          (Lo => (-10.8 + Start * 0.78 + H, Side - 0.61, H * 0.83 - 0.26),
                           Size => (21.8 - Start * 0.62 - L * 0.85 - H, 1.29, 1.05 + 0.23 * L),
                           Round => 0.25, Taper => 0.12, others => <>);
                     end;
                  end loop;
                  Hay_L (K) := Many_Boxes (Loose, Tint'Access);
               end;
            else
               Hay_L (K) := Many_Boxes (B, Tint'Access);
            end if;
            Hay_Made (K) := True;
         end;
      end if;
      Put_In (Hay_L (K), F);
   end Bundle;
begin
   if In_Field then
      Bundle (Base);
      return;
   end if;
   --  Two tied bundles across a metre. Stack larger stocks upwards,
   --  keeping the whole stack on its own cell.
   declare
      Loads : constant Positive := Positive'Min (8, Count);
      Layers : constant Positive := (Loads + 1) / 2;
      Floor_H : constant Float := (if Where = Under_Cap then 0.15 else 0.0);
      Eaves : constant Float := Floor_H + Float (Layers) * 0.26 + 0.09;
   begin
      for I in 0 .. Loads - 1 loop
         declare
            Across : constant Float := (if I = Loads - 1 and then Loads mod 2 = 1 then 0.0
                                        elsif I mod 2 = 0 then -0.19 else 0.19);
            Sign : constant Float := (if I mod 2 = 0 then 1.0 else -1.0);
         begin
            Bundle ((Base.X * Sign, Base.Y * Sign, Up,
                     Base.O + Base.Y * Across + Up * (Floor_H + 0.26 * Float (I / 2))));
         end;
      end loop;
      if Where = Under_Cap then
         --  Slatted foot, corner stakes and a little two-pitch straw
         --  cap. Raise it with the stack as more hay comes in.
         Put_In (Kit (Rick_Foot,
           [(Lo => (-9.0, -7.0, 0.0), Size => (18.0, 1.6, 2.0), others => <>),
            (Lo => (-9.0,  5.4, 0.0), Size => (18.0, 1.6, 2.0), others => <>),
            (Lo => (-8.6, -8.0, 2.0), Size => (3.8, 16.0, 1.0), others => <>),
            (Lo => (-2.0, -8.0, 2.0), Size => (4.0, 16.0, 1.0), others => <>),
            (Lo => ( 4.8, -8.0, 2.0), Size => (3.8, 16.0, 1.0), others => <>)]), Base);
         for J in 0 .. 1 loop
            declare
               Sign : constant Float := Float (J * 2 - 1);
               Down : constant Vec3 := Normalize (Base.Y * Sign - Up * 0.62);
               Along : constant Vec3 := Base.X * (-Sign);
            begin
               Put_In (Kit (Rick_Posts,
                 [(Lo => (-9.35, 7.48, 0.0), Size => (1.3, 1.3, 20.0), others => <>),
                  (Lo => ( 8.05, 7.48, 0.0), Size => (1.3, 1.3, 20.0), others => <>)]),
                 (Base.X * Sign, Base.Y * Sign, Up * Eaves, Base.O));
               Lay_Thatch (Rick_Cap,
                 [(Lo => (-9.95, -1.6, -0.2), Size => (19.9, 1.8, 11.9), Round => 0.32, others => <>),
                  (Lo => (-9.9, -2.1, 9.1), Size => (19.8, 0.75, 2.7), Round => 0.32, others => <>)],
                 (Along, Cross (Down, Along), Down, Base.O + Up * (Eaves + 0.31)));
            end;
         end loop;
      end if;
   end;
end Put_Hay;
