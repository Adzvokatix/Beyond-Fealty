--  One load of the tool rack, made up for two hands. Spare tools are the
--  same models that hang on the standing rack, laid head to tail under
--  cords. Dimensions are in body pixels from the bottom centre, with X
--  lengthwise. Castle.Caravan.Rack_Grip gives the height of the palms.
with Castle.Fishing_Tackle;
separate (Castle.Props)
procedure Put_Rack_Load (Ground : Vec3; Turn : Float; Kind : Castle.Caravan.Rack_Load;
                         Count : Positive := Positive'Last) is
   use Castle.Caravan;
   A : constant Vec3 := (Cos (Turn), Sin (Turn), 0.0);
   B : constant Vec3 := (-Sin (Turn), Cos (Turn), 0.0);
   Up : constant Vec3 := (0.0, 0.0, 1.0);
   function Point (X, Y, Z : Float) return Vec3 is (Ground + (A * X + B * Y + Up * Z) * Px);

   --  Tools on loan stay with their owners when the rack moves.
   function Lot (Full : Positive) return Positive is (Positive'Min (Count, Full));
   function Row (J : Positive) return Float is (Float (J) - 0.5 * Float (Lot (3) + 1));

   --  Every second tool is turned end for end about the middle, so X
   --  and Y place the first of each pair. Flat lays the working face to
   --  one side, On_Edge turns it upwards.
   function Way (N : Positive) return Float is (if N mod 2 = 1 then 1.0 else -1.0);
   function Flat (N : Positive; X, Y, Z : Float) return Frame is
     (Up * (-1.0), B * Way (N), A * Way (N), Point (X * Way (N), Y * Way (N), Z));
   function On_Edge (N : Positive; X, Y, Z : Float) return Frame is
     (B * Way (N), Up, A * Way (N), Point (X * Way (N), Y * Way (N), Z));

   --  One turn of 13.5 mm cord. Each strand covers the corner it starts
   --  from and stops short of the next.
   Cord : constant := 0.27;
   Half : constant := Cord / 2.0;
   type Corner is record
      Y, Z : Float;
   end record;
   type Corners is array (Positive range <>) of Corner;
   function Strand (X : Float; From, To : Corner) return Frame is
      D : constant Vec3 := (B * (To.Y - From.Y) + Up * (To.Z - From.Z)) * Px;
      Along : constant Vec3 := D * (1.0 / Sqrt (Dot (D, D)));
      Thin : constant Float := Cord / 0.6;         --  a lead rope measures 0.6 across
   begin
      return (A * Thin, Cross (Along, A) * Thin, D, Point (X, From.Y, From.Z) - Along * (Half * Px));
   end Strand;
   procedure Tie (X : Float; C : Corners) is
      Turns : Castle.Figures.Placements (C'Range);
   begin
      for J in C'Range loop
         Turns (J) := Strand (X, C (J), C (if J = C'Last then C'First else J + 1));
      end loop;
      Castle.Figures.Add_Rigid (Lead_Rope, Turns);
   end Tie;
   procedure Tie_Both (X : Float; C : Corners) is
   begin
      Tie (-X, C);
      Tie (X, C);
   end Tie_Both;
   --  Snug against timber with these edges.
   function Around (Left, Right, Low, High : Float) return Corners is
     ([(Left - Half, Low - Half), (Right + Half, Low - Half),
       (Right + Half, High + Half), (Left - Half, High + Half)]);
begin
   case Kind is
      when Pail_1 .. Pail_4 =>
         Put (Pail (False), Ground, Turn);

      when Outer_Posts | Inner_Posts | Shelf_Kit | Upper_Sill | Lower_Sill =>
         --  The second row and board are the other halves, end for end.
         Put (Road_Look (case Kind is
                            when Outer_Posts | Inner_Posts => Post_Row,
                            when Shelf_Kit => Shelf_Parts,
                            when others => Half_Sill),
              Ground, (if Kind in Inner_Posts | Lower_Sill then Turn + Ada.Numerics.Pi else Turn));
         if Kind = Inner_Posts then
            --  In the reversed row's own frame. These ties stay on
            --  when the cart's lashings come off.
            Castle.Fishing_Tackle.Put_Packed ((A * (-1.0), B * (-1.0), Up, Ground));
         end if;

      when Roll_1 | Roll_2 =>
         --  Three builders' kits. Canvas covers each haft and the small
         --  tools beside it. The palms close on the ends of the bundle.
         if not Packs_Made then
            Make_Packs;
         end if;
         Castle.Figures.Add_Rigid (Mallet, [for J in 1 .. Lot (3) => On_Edge (J, -1.775, 2.5 * Row (J), 2.0)]);
         Castle.Figures.Add_Rigid
           (Packs (Bolt), [for J in 1 .. Lot (3) => (A * 0.266, B * 0.27, Up * 0.284,
                                               Point (-1.425 * Way (J), 2.5 * Row (J), 0.95))]);
         Tie_Both (0.5, Around (-1.05 - 1.25 * Float (Lot (3) - 1), 1.05 + 1.25 * Float (Lot (3) - 1), 0.95, 3.05));

      when Pick_Bundle =>
         Castle.Figures.Add_Rigid
           (Pickaxe, [for J in 1 .. Lot (4) => Flat (J, 4.0, 0.45, 0.67 + 1.30 * Float ((J - 1) / 2))]);
         Tie_Both (2.6, Around (-0.84, 0.84, 0.28, 1.06 + 1.30 * Float ((Lot (4) - 1) / 2)));

      when Spade_Bundle =>
         --  Two stacks of three. A cinch draws both sides of each loop
         --  together where the hands lift it.
         Castle.Figures.Add_Rigid
           (Shovel, [for J in 1 .. Lot (6) => On_Edge (J, -10.55, 1.9, 0.72 + 0.90 * Float ((J - 1) / 2))]);
         Tie (-3.8, Around (-2.25, 2.5, 0.27, 2.97));
         Tie (3.8, Around (-2.5, 2.25, 0.27, 2.97));
         Castle.Figures.Add_Rigid
           (Lead_Rope, [Strand (-3.8, (0.0, 0.27 + Half), (0.0, 2.97 + Half)),
                        Strand (3.8, (0.0, 0.27 + Half), (0.0, 2.97 + Half))]);

      when Edge_Bundle =>
         --  Three sickles. The blades interlock under the cords and the
         --  handles point outwards, two in one hand and one in the other.
         Castle.Figures.Add_Rigid
           (Sickle, [for J in 1 .. Lot (3) => On_Edge (J, -3.8, 0.0, 0.42 + 0.58 * Float (J - 1))]);
         Tie_Both (0.35, Around (-0.72, 0.72, 0.27, 0.57 + 0.58 * Float (Lot (3) - 1)));

      when Axe_Bundle =>
         --  Heads at both ends, just beyond the hands.
         Castle.Figures.Add_Rigid
           (Axe, [for J in 1 .. Lot (4) => Flat (J, -4.2, 0.58, 0.72 + 1.42 * Float ((J - 1) / 2))]);
         Tie_Both (2.6, Around (-1.13, 1.13, 0.27, 1.17 + 1.42 * Float ((Lot (4) - 1) / 2)));

      when Bow_Bundle =>
         --  Three quivers side by side with the staves above them. Slings
         --  round the middle quiver pass between staves and strings.
         Castle.Figures.Add_Rigid (Quiver, [for J in 1 .. Lot (3) => On_Edge (J, -4.0, 2.7 * Row (J), 1.37)]);
         for J in 1 .. Lot (3) loop
            Put_Bow (Flat (1, 0.0, 0.3, 2.07 + 1.20 * Float (J)));
         end loop;
         Tie_Both (2.6, Around (-3.8, 3.8, 0.27, 2.47));
         Tie_Both (2.2, [(-1.235, 0.135), (1.235, 0.135), (1.235, 1.6), (0.76, 6.305), (-0.40, 6.305), (-1.235, 1.6)]);

      when Spoon_Bundle =>
         --  Two loops to carry it by. On the ground they keep the haft
         --  level with the bowl.
         Put_In (Ladle, Flat (1, 6.775, 0.0, 1.0));
         Tie_Both (3.8, Around (-0.34, 0.34, 0.27, 1.34));
   end case;
end Put_Rack_Load;
