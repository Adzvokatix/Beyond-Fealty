separate (Castle.Props)
procedure Put_Tent (Base : Frame; Width, Depth : Float; Mark : Positive;
                    Cleared : Boolean; Packed : Natural; Outside : Boolean := False;
                    Ground : access function (X, Y, Near_Z : Float) return Float := null;
                    Raising : Float := 1.0; Folding : Float := 0.0;
                    Rolled : Castle.Canvas.Bed_Rolls := [others => False]) is
   use Castle.Colors;
   subtype Dye is Canvas_Part range Madder .. Moss;
   Stripe : constant array (Dye) of Hex_Code :=
     [Madder => Heraldic_Crimson, Woad => Royal_Indigo, Moss => Forest_Gold_Green];
   Hem : constant Dye := Dye'Val (Dye'Pos (Dye'First) + (Mark - 1) mod Stripe'Length);
   Half : constant Float := Width * 0.5;
   Run : constant Float := Depth * 0.5;
   Eave : constant := 1.96;
   Peak : constant Float := Tent_Ridge_M - (if Mark in 1 | 7 then 0.23 else 0.37 + Float (Mark mod 3) * 0.085);
   Rise : constant Float := Peak - Eave;
   Ends : constant array (1 .. 2) of Float := [-1.0, 1.0];

   --  Two curtains share an atlas layout. The cut hems and the
   --  stitching stay the same size on short and full-width tents.
   procedure Sew (D : Dye) is
      Piece : Tent_Trim := Gable;
      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         Shade : constant Float := 0.89 + 0.17 * H;
         Hue : Hex_Code := Daub_Clay;
      begin
         if Piece = Pennon then
            if Box <= 4 then
               Hue := (if Box = 1 then Weathered_Oak else Aged_Gold);
            elsif D = Madder then
               --  The lord's crenellated tower, with an open gate.
               Hue := (if (Box in 7 .. 13 and then V in 2 .. 8
                            and then not (Box in 9 .. 11 and then V < 5))
                         or else (Box in 7 | 10 | 13 and then V in 9 .. 10)
                       then Aged_Gold else Heraldic_Crimson);
            else
               Hue := (if (Box in 9 .. 10 and then V in 2 .. 10)
                         or else (Box in 7 .. 12 and then V in 7 .. 8)
                       then Daub_Clay else Royal_Indigo);
            end if;
         elsif Piece = Peg then
            Hue := (if Box = 2 then Sand_Tan else Weathered_Oak);
         elsif Piece = Finial then
            Hue := (case Box is when 1 => Warm_Umber, when 2 => Stripe (D), when others => Aged_Gold);
         elsif Piece = Tieback then
            Hue := (if Box in 2 | 3 then Aged_Leather elsif Box = 4 then Stripe (D) else Daub_Clay);
         elsif Piece = Gable then
            if Box in 8 | 9 or else (V in 0 | 1 and then Box mod 2 = 1) then
               Hue := Stripe (D);
            elsif U = 0 then
               Hue := Sand_Tan;
            end if;
         elsif Piece = Valance then
            Hue := (if V = 0 then Aged_Gold elsif U = 1 and then V = 1 then Daub_Clay else Stripe (D));
         elsif Piece = Curtain then
            if V in 1 | 3 | Hf - 3 or else (U = Wf - 1 and then V mod 3 = 1) then
               Hue := Stripe (D);
            elsif V = 0 or else (U = 0 and then F in Pos_Y | Neg_Y) then
               Hue := Sand_Tan;
            end if;
         end if;
         return Hex (Hue, Shade * (if Piece in Gable | Curtain and then Box mod 2 = 1 then 0.94 else 1.0));
      end Paint;

      Panels : Box_Specs (1 .. 16);
   begin
      for J in Panels'Range loop
         declare
            Q : constant Float := abs (Float (J) - 8.5) / 8.0;
         begin
            Panels (J) := (Lo => (4.0 * Float (J - 9) - 0.06, -0.42, -0.4),
                           Size => (4.13, 0.70, 20.0 * (1.0 - Q) * (1.0 - 0.40 * Q) + 0.5), others => <>);
         end;
      end loop;
      Tent_Parts (D, Piece) := Many_Boxes (Panels, Paint'Access);
      Piece := Valance;
      for J in Panels'Range loop
         declare
            Drop : constant Float := (if J mod 4 in 2 | 3 then 3.2 else 2.6);
         begin
            Panels (J) := (Lo => (4.0 * Float (J - 9) - 0.05, -0.48, -Drop),
                           Size => (4.12, 0.91, Drop + 0.30), Round => 0.44, others => <>);
         end;
      end loop;
      Tent_Parts (D, Piece) := Many_Boxes (Panels, Paint'Access);
      Piece := Curtain;
      for J in 1 .. 8 loop
         Panels (J) := (Lo => (5.0 * Float (J - 5) - 0.18, (if J mod 2 = 1 then -0.6 else -0.25), 0.0),
                        Size => (5.36, 0.91, 39.2), Round => 0.28, others => <>);
      end loop;
      Tent_Parts (D, Piece) := Many_Boxes (Panels (1 .. 8), Paint'Access);
      Piece := Tieback;
      Tent_Parts (D, Piece) := Many_Boxes
        ([(Lo => (-1.55, -1.2, 0.0), Size => (3.1, 2.4, 33.2), Round => 0.85, others => <>),
          (Lo => (-1.7, -1.4, 12.3), Size => (3.4, 2.8, 1.3), Round => 0.52, others => <>),
          (Lo => (-1.76, -1.5, 13.8), Size => (3.5, 3.0, 0.7), Round => 0.34, others => <>),
          (Lo => (-1.36, -1.4, 0.9), Size => (2.72, 2.8, 1.2), others => <>)], Paint'Access);
      Piece := Finial;
      Tent_Parts (D, Piece) := Many_Boxes
        ([(Lo => (-0.54, -0.54, -2.8), Size => (1.08, 1.08, 5.3), Round => 0.4, others => <>),
          (Lo => (-1.32, -1.32, 0.0), Size => (2.64, 2.64, 1.36), others => <>),
          (Lo => (-0.97, -0.97, 1.4), Size => (1.94, 1.94, 1.54), Round => 0.58, others => <>),
          (Lo => (-0.49, -0.49, 2.8), Size => (0.98, 0.98, 0.93), Round => 0.44, others => <>)], Paint'Access);
      Piece := Peg;
      Tent_Parts (D, Piece) := Many_Boxes
        ([(Lo => (-0.53, -0.53, -1.4), Size => (1.06, 1.06, 5.6), others => <>),
          (Lo => (-0.70, -0.70, 2.3), Size => (1.40, 1.40, 0.88), others => <>)], Paint'Access);
      if D in Madder | Woad then
         --  A pair of tapering standards on the travellers' tent. The
         --  short strips turn and droop toward the two trailing tips.
         Piece := Pennon;
         declare
            Flag : Box_Specs (1 .. 20);
         begin
            Flag (1) := (Lo => (-0.46, -0.46, 1.0), Size => (0.92, 0.92, 17.7), others => <>);
            Flag (2) := (Lo => (-0.78, -0.78, 17.6), Size => (1.56, 1.56, 1.6), Round => 0.44, others => <>);
            Flag (3) := (Lo => (-0.56, -0.56, 4.5), Size => (1.16, 1.12, 0.64), others => <>);
            Flag (4) := (Lo => (-0.56, -0.56, 16.3), Size => (1.16, 1.12, 0.64), others => <>);
            for I in 0 .. 15 loop
               declare
                  Fold : constant Float := Sin (Float (I) * 0.51) * 0.63;
                  Drop : constant Float := Float (I) * 0.10;
                  Tip  : constant Float := Float (Integer'Max (0, I - 10)) * 1.1;
               begin
                  Flag (5 + I) := (Lo => (Float (I) * 1.23, Fold - 0.22,
                                            4.5 - Drop + (if I >= 11 and then D = Woad then Tip else 0.0)),
                                   Size => (1.28, 0.46, 12.5 - Tip), others => <>);
               end;
            end loop;
            Tent_Parts (D, Piece) := Many_Boxes (Flag, Paint'Access);
         end;
      end if;
   end Sew;

   procedure Make_Parts is
      Part : Canvas_Part := Support;

      function Paint (Box : Positive; F : Face; U, V, Wf, Hf : Natural; H : Float) return Unsigned_32 is
         Grain : constant Float := 0.92 + 0.14 * H;
      begin
         if Part in Dye then
            if Box = 2 or else (F in Pos_Z | Neg_Z and then U = Wf - 3) then
               return Hex (Stripe (Part), Grain * 0.95);
            elsif Box = 3 or else (F in Pos_Z | Neg_Z and then (V = 0 or else V + 1 = Hf)) then
               return Hex (Daub_Clay, (if U mod 3 = 1 then 0.77 else 0.96));
            end if;
            --  The cloth bolts weather to different shades. Keep a
            --  narrow woven line just inside the gable binding.
            if F in Pos_Z | Neg_Z and then U = 2 and then V mod 3 = 1 then
               return Hex (Stripe (Part), Grain * 1.12);
            end if;
            return Hex (Daub_Clay, Grain * (if (U + V) mod 2 = 0 then 1.01 else 0.96)
                        * (case Part is when Madder => 1.14, when Moss => 0.91, when others => 1.0));
         elsif Part = Straw_Roll then
            if Box = 1 then
               return Paint_Pallet (F, U, V, Wf, Hf, H);
            end if;
            return Hex (Aged_Leather, Grain);
         elsif Part = Bundle and then Box = 3 then
            return Hex (Daub_Clay, Grain);
         elsif Part = Cord or else (Part = Support and then Box in 3 .. 5)
           or else (Part = Bundle and then Box >= 4)
         then
            return Hex (Sand_Tan, (if (U + V) mod 2 = 0 then 1.7 else 1.3));
         elsif (Part = Support and then Box = 2) or else (Part = Spar and then U in 0 | Wf - 1) then
            return Hex (Weathered_Oak, Grain);
         end if;
         return Hex (Warm_Umber, Grain * (if U mod 3 = 0 then 1.10 else 0.95));
      end Paint;
   begin
      Canvas_L (Support) := Many_Boxes
        ([(Lo => (-0.9, -0.9, -0.4), Size => (1.8, 1.8, 37.6), Round => 0.38, others => <>),
          (Lo => (-1.25, -1.25, 0.0), Size => (2.5, 2.5, 3.4), others => <>),
          (Lo => (-1.2, -1.2, 34.8), Size => (2.4, 2.4, 1.4), others => <>),
          (Lo => (-1.1, -1.1, 33.9), Size => (2.2, 2.2, 0.6), others => <>),
          (Lo => (-1.15, -1.15, 2.8), Size => (2.3, 2.3, 0.7), others => <>)], Paint'Access);
      Part := Spar;
      Canvas_L (Part) := Many_Boxes
        ([(Lo => (0.0, -0.65, -0.65), Size => (40.0, 1.30, 1.30), Round => 0.31, others => <>)], Paint'Access);
      Part := Cord;
      Canvas_L (Part) := Many_Boxes
        ([(Lo => (0.0, -0.20, -0.20), Size => (40.0, 0.40, 0.40), others => <>)], Paint'Access);
      Part := Bundle;
      Canvas_L (Part) := Many_Boxes
        ([(Lo => (-20.0, -2.2, 0.0), Size => (40.0, 2.1, 1.9), Round => 0.4, others => <>),
          (Lo => (-19.5, 0.0, 0.0), Size => (39.5, 2.1, 1.9), Round => 0.4, others => <>),
          (Lo => (-13.0, -2.4, 1.7), Size => (26.0, 4.8, 4.2), Round => 1.3, others => <>),
          (Lo => (-9.0, -2.6, -0.1), Size => (0.9, 5.2, 6.2), Round => 0.3, others => <>),
          (Lo => (8.1, -2.6, -0.1), Size => (0.9, 5.2, 6.2), Round => 0.3, others => <>)], Paint'Access);
      Part := Straw_Roll;
      Canvas_L (Part) := Many_Boxes
        ([(Lo => (-8.0, -3.3, 0.0), Size => (16.0, 6.6, 5.6), Round => 1.5, others => <>),
          (Lo => (-5.1, -3.5, -0.1), Size => (0.8, 7.0, 5.8), Round => 1.4, others => <>),
          (Lo => (4.3, -3.5, -0.1), Size => (0.8, 7.0, 5.8), Round => 1.4, others => <>)], Paint'Access);
      for D in Dye loop
         Part := D;
         Sew (D);
         --  One half length of a canvas breadth, turned down at the
         --  gable end. Overlap the neighbouring seam on both axes.
         Canvas_L (Part) := Many_Boxes
           ([(Lo => (-0.15, -0.12, -0.48), Size => (21.75, 10.24, 0.56), Round => 0.0, others => <>),
             (Lo => (0.0, -0.08, -2.12), Size => (0.55, 10.16, 1.8), Round => 0.0, others => <>),
             (Lo => (-0.13, 0.0, -2.25), Size => (0.7, 10.0, 0.42), Round => 0.0, others => <>)], Paint'Access);
      end loop;
      Tent_Made := True;
   end Make_Parts;

   function Point (X, Y, Z : Float) return Vec3 is (Base.O + Base.X * X + Base.Y * Y + Base.Z * Z);

   function Foot (X, Y : Float) return Vec3 is
      P : Vec3 := Point (X, Y, 0.0);
   begin
      if Outside and then Ground /= null then
         P.Z := Float'Max (P.Z - 0.50, Float'Min (P.Z, Ground (P.X, P.Y, P.Z)));
      end if;
      return P;
   end Foot;

   function Rod (A, B : Vec3) return Frame is
      X : constant Vec3 := (B - A) * 0.5;
      Y : constant Vec3 := Normalize (Cross (Base.Z, X));
   begin
      return (X, Y, Normalize (Cross (X, Y)), A);
   end Rod;

   Supports : Castle.Figures.Placements (1 .. 4);
   Rails : Castle.Figures.Placements (1 .. 7);
   Ties : Castle.Figures.Placements (1 .. 4);
   Cloth : Castle.Figures.Placements (1 .. 16);
   N, Count : Natural := 0;
   Fall : constant Float := 0.045 + 0.012 * Float (Mark mod 4);
   function Height (Fraction : Float) return Float is
     (Peak - Rise * Fraction - 0.30 * Fraction * (1.0 - Fraction));

   procedure Cover (Spread : Float) is
   begin
      --  The two halves meet in a shallow dip. Work in opposite
      --  directions from the two gables to keep every face outward.
      for Dir of Ends loop
         for K in -4 .. 3 loop
            declare
               L : constant Float := Float (K) * 0.25 * Spread;
               R : constant Float := L + 0.25 * Spread;
               P : constant Vec3 := Point (-Dir * Run, Dir * Half * L, Height (abs L));
               Q : constant Vec3 := Point (-Dir * Run, Dir * Half * R, Height (abs R));
               X : constant Vec3 := (Base.X * (Dir * Run) - Base.Z * Fall) * (1.0 / 1.07);
               Y : constant Vec3 := (Q - P) * 2.0;
            begin
               Count := Count + 1;
               Cloth (Count) := (X, Y, Normalize (Cross (X, Y)), P);
            end;
         end loop;
      end loop;
      Castle.Figures.Add_Rigid (Canvas_L (Hem), Cloth);
   end Cover;
begin
   if not Tent_Made then
      Make_Parts;
   end if;
   if Folding >= Castle.Canvas.Roof_Down then
      --  Bind the spars at the foot, then stack the bedrolls and
      --  lift the bundle over them. A borrowed bed breaks the stack.
      declare
         Places : constant Positive := Positive (Width / Castle.Canvas.Spacing);
         All_Tied : constant Boolean := (for all J in 1 .. Places => Rolled (J));
         function Ease (T : Float) return Float is
           (if T <= 0.0 then 0.0 elsif T >= 1.0 then 1.0 else T * T * (3.0 - 2.0 * T));
         Pile : constant Float := (if All_Tied then Ease ((Folding - 0.90) / 0.065) else 0.0);
         Lift : constant Float := (if All_Tied then Ease ((Folding - 0.94) / 0.06) else 0.0);
      begin
         for J in 1 .. Places loop
            if Rolled (J) then
               declare
                  Slot : constant Float := (Float (J) - Float (Places + 1) * 0.5) * Castle.Canvas.Spacing;
                  Top : constant Boolean := (if Places = 3 then J = 2 else J = 1 or else J = 4);
                  Y : constant Float := (if Slot = 0.0 then 0.0 elsif Slot < 0.0 then -0.41 else 0.41);
                  --  Lift the upper pair before gathering the rolls.
                  --  Keep the left and right rolls on their own sides.
                  Slide : constant Float := Ease ((Pile - 0.25) / 0.75);
                  Z : constant Float := (if Top then 0.28 * Ease (Pile / 0.25) + 0.48 * Pile * (1.0 - Pile) else 0.0);
               begin
                  Put_In (Canvas_L (Straw_Roll), (Base.Y, Base.X * (-1.0), Base.Z,
                          Point (0.68, Slot + (Y - Slot) * Slide, Z)));
               end;
            end if;
         end loop;
         Put_In (Canvas_L (Bundle), (Base.Y, Base.X * (-1.0), Base.Z,
                 Point (-1.06 + 1.74 * Lift, 0.0, Lift * 0.56 + 1.65 * Lift * (1.0 - Lift))));
      end;
      return;
   end if;
   if Packed > 0 then
      --  A pair of rolls side by side. Centre an odd roll on the
      --  last layer and bind the canvas over the two lengths of pole.
      for K in 1 .. Packed loop
         declare
            Y : constant Float := (if K = Packed and K mod 2 = 1 then 0.0 elsif K mod 2 = 1 then -0.41 else 0.41);
            Z : constant Float := 0.28 * Float ((K - 1) / 2);
         begin
            Put_In (Canvas_L (Straw_Roll), (Base.Y, Base.X * (-1.0), Base.Z, Point (0.68, Y, Z)));
         end;
      end loop;
      Put_In (Canvas_L (Bundle), (Base.Y, Base.X * (-1.0), Base.Z, Point (0.68, 0.0, 0.28 * Float ((Packed + 1) / 2))));
      return;
   end if;
   for End_X of Ends loop
      for Side of Ends loop
         declare
            X : constant Float := End_X * (Run - Castle.Canvas.Inset);
            Y : constant Float := Side * (Half - Castle.Canvas.Edge);
            Top : constant Vec3 := Point (X, Y, Eave - 0.156);
            Heel : constant Vec3 := Foot (X, Y);
         begin
            N := N + 1;
            if Raising < 0.64 then
               declare
                  --  The far pair goes up first. Pivot each pole on
                  --  its planted end, preserving its actual length.
                  T : constant Float := Float'Max (0.0, Float'Min (1.0,
                    (Raising - (if End_X > 0.0 then 0.0 else 0.32)) / 0.32));
                  Lean : constant Float := 1.51 * (1.0 - T * T * (3.0 - 2.0 * T)) * End_X;
                  Z : constant Vec3 := Base.Z * Cos (Lean) - Base.X * Sin (Lean);
               begin
                  Supports (N) := (Cross (Base.Y, Z), Base.Y, Z * ((Top.Z - Heel.Z) / (Eave - 0.156)), Heel);
               end;
            else
               Supports (N) := (Base.X, Base.Y, (Top - Heel) * (1.0 / (Eave - 0.156)), Heel);
            end if;
            Rails (N) := Rod (Top, Point (X, 0.0, Peak - 0.156));
            Ties (N) := Rod (Point (X, Y, Eave - 0.40), Point (X - End_X * 0.37, Y, Eave - 0.156));
         end;
      end loop;
   end loop;
   Castle.Figures.Add_Rigid (Canvas_L (Support), Supports);
   if Cleared or else Raising < 0.64 then
      return;
   end if;
   for K in -1 .. 1 loop
      declare
         Y : constant Float := Float (K) * (Half - Castle.Canvas.Edge);
         Z : constant Float := (if K = 0 then Peak else Eave) - 0.156;
      begin
         Rails (6 + K) := Rod (Point (-Run, Y, Z), Point (Run, Y, Z));
      end;
   end loop;
   Castle.Figures.Add_Rigid (Canvas_L (Spar), Rails);
   Castle.Figures.Add_Rigid (Canvas_L (Cord), Ties);
   if Raising < 0.78 then
      --  Haul the roll up the front gable on a line over the ridge.
      declare
         U : constant Float := (Raising - 0.64) / 0.14;
         Roll : constant Vec3 := Point (-0.76 - (Run - 0.76) * U, 0.0, Peak * U);
         Loop_At : constant Vec3 := Point (-Run, 0.0, Peak + 0.16);
      begin
         if not Packs_Made then
            Make_Packs;
         end if;
         Put_In (Packs (Bolt), (Base.Y, Base.X * (-1.0), Base.Z, Roll));
         Put_Stretched (Lead_Rope, Roll + Base.Z * 0.12, Loop_At);
         Put_Stretched (Lead_Rope, Loop_At, Point (-Run - 0.27, 0.0, 1.04));
      end;
      return;
   elsif Raising < 1.0 then
      Cover (0.08 + 0.92 * (Raising - 0.78) / 0.22);
      return;
   end if;

   --  Sew the end cloth above the openings. The valance is cut in
   --  lobes, and each ridge end has a wooden pin and a gilded cap.
   for End_X of Ends loop
      declare
         Along : constant Vec3 := Base.Y * End_X;
         Outward : constant Vec3 := Base.X * End_X;
         O : constant Vec3 := Point (End_X * (Run - 0.034), 0.0, Eave);
         F : Frame := (Along * (Width / 3.2), Outward * (-1.0), Base.Z, O);
      begin
         Put_In (Tent_Parts (Hem, Gable), (F.X, F.Y, F.Z * Rise, F.O));
         F.O := F.O + Outward * 0.025;
         Put_In (Tent_Parts (Hem, Valance), F);
         Put_In (Tent_Parts (Hem, Finial), (Base.X, Base.Y, Base.Z, O + Base.Z * Rise));
         if Mark = 7 then
            Put_In (Tent_Parts ((if End_X < 0.0 then Madder else Woad), Pennon),
                    (Base.Y, Base.X * (-1.0), Base.Z, O + Base.Z * Rise));
         end if;
         if Outside and then End_X > 0.0 then
            Put_In (Tent_Parts (Hem, Curtain),
                    (Along * Half, Outward * (-1.0), Base.Z * 1.28, O - Base.Z * 2.48));
         end if;
         for Side of Ends loop
            declare
               Top : constant Vec3 := Point (End_X * Run, Side * Half, Eave - 0.04);
               Stake : constant Vec3 := Foot (End_X * (Run + Castle.Canvas.Guy_X),
                                              Side * (Half + Castle.Canvas.Guy_Y));
               Tilt : constant Vec3 := Base.X * (End_X * 0.19) + Base.Y * (Side * 0.13);
            begin
               if Outside then
                  Put_In (Tent_Parts (Hem, Peg),
                          (Base.X, Base.Y, Base.Z * 1.5 + Tilt, Stake - Base.Z * 0.12));
                  Ties (1) := Rod (Top, Stake + Base.Z * 0.083 + Tilt * 0.13);
                  Put_In (Canvas_L (Cord), Ties (1));
               else
                  Put_In (Tent_Parts (Hem, Tieback),
                          (Base.X, Base.Y, Base.Z,
                           Point (End_X * (Run - Castle.Canvas.Inset), Side * (Half - 0.028), 0.20)));
               end if;
            end;
         end loop;
      end;
   end loop;

   for Side of Ends loop
      declare
         A : constant Vec3 := Base.X * Side;
         O : constant Vec3 := Point (0.0, Side * Half, Eave - Fall);
      begin
         if Outside then
            Put_In (Tent_Parts (Hem, Curtain),
                    (A * Run, Base.Y * Side, Base.Z * 1.28, O - Base.Z * 2.45));
         end if;
         Put_In (Tent_Parts (Hem, Valance), (A * (Depth / 3.2), Base.Y * Side, Base.Z, O));
      end;
   end loop;

   Cover (1.0);
end Put_Tent;
