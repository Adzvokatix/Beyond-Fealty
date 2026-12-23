package body Castle.Tiling_Noise is
   use type Castle.Hash.U64;

   function Texel (Seed : Castle.Hash.U64; X, Y : Index) return Interfaces.Unsigned_8 is
      function Lattice (P, I, J : Integer) return Float is
        (Castle.Hash.Unit_3 (Seed + 77, I mod P, J mod P, P));
      function Smooth_T (T : Float) return Float is (T * T * (3.0 - 2.0 * T));
      V   : Float := 0.0;
      Amp : Float := 0.5;
      P   : Integer := 4;
   begin
      for Octave in 1 .. 5 loop
         declare
            Fx : constant Float := Float (X) * Float (P) / Float (Size);
            Fy : constant Float := Float (Y) * Float (P) / Float (Size);
            I  : constant Integer := Integer (Float'Floor (Fx));
            J  : constant Integer := Integer (Float'Floor (Fy));
            Tx : constant Float := Smooth_T (Fx - Float (I));
            Ty : constant Float := Smooth_T (Fy - Float (J));
            A  : constant Float := Lattice (P, I, J) + (Lattice (P, I + 1, J) - Lattice (P, I, J)) * Tx;
            B  : constant Float := Lattice (P, I, J + 1)
                                   + (Lattice (P, I + 1, J + 1) - Lattice (P, I, J + 1)) * Tx;
         begin
            V := V + Amp * (A + (B - A) * Ty);
         end;
         Amp := Amp * 0.5;
         P   := P * 2;
      end loop;
      return Interfaces.Unsigned_8 (Float'Max (0.0, Float'Min (255.0, V / 0.97 * 255.0)));
   end Texel;

   function Sample (Seed : Castle.Hash.U64; U, V : Float) return Float is
      --  Normalized texture coordinates put (0, 0) between four
      --  texels. Wrap both neighbours separately across that seam.
      X : constant Float := U * Float (Size) - 0.5;
      Y : constant Float := V * Float (Size) - 0.5;
      I : constant Integer := Integer (Float'Floor (X));
      J : constant Integer := Integer (Float'Floor (Y));
      Tx : constant Float := X - Float (I);
      Ty : constant Float := Y - Float (J);
      function Row (K : Integer) return Float is
         A : constant Float := Float (Texel (Seed, I mod Size, K mod Size));
         B : constant Float := Float (Texel (Seed, (I + 1) mod Size, K mod Size));
      begin
         return A + (B - A) * Tx;
      end Row;
      A : constant Float := Row (J);
      B : constant Float := Row (J + 1);
   begin
      return (A + (B - A) * Ty) / 255.0;
   end Sample;
end Castle.Tiling_Noise;
