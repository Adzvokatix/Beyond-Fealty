with Castle.Dims;

package body Castle.Road_Bounds is
   function Column (Metres : Float) return Integer is
      Scaled : constant Float := Metres * Float (Castle.Dims.Blocks_Per_Meter);
      --  Every block index here is exactly representable as a Float.
      --  Round once. If the result is above the sample, the floor is
      --  its predecessor, including for negative samples and ties.
      Nearest : constant Integer := Integer (Scaled);
      Index : constant Integer := (if Float (Nearest) > Scaled then Nearest - 1 else Nearest);
   begin
      pragma Assert (Index = Integer (Float'Floor (Scaled)));
      return Index;
   end Column;

   procedure Prepare (Roads : out Grid; Paths : Boxes; Reach_M : Float) is
      --  Strip_Or_Between accepts a gap only beside a strip in the
      --  four cardinal directions. Pad the spoke reach by another
      --  column for rounding when the sample crosses a block edge.
      Join_B : constant := 1;
      Spoke_B : constant Integer := Integer (Float'Ceiling (4.0 * Reach_M)) + 1;

      procedure Paint (Margin : Natural; Value : Mark) is
      begin
         for P of Paths loop
            --  Expand before clipping. Either the neighbouring strip
            --  or the rest of a diagonal can be outside the search.
            for Y in Integer'Max (Roads'First (1), P.Y0 - Margin) .. Integer'Min (Roads'Last (1), P.Y1 + Margin) loop
               for X in Integer'Max (Roads'First (2), P.X0 - Margin) .. Integer'Min (Roads'Last (2), P.X1 + Margin) loop
                  Roads (Y, X) := Value;
               end loop;
            end loop;
         end loop;
      end Paint;
   begin
      Roads := [others => [others => Distant]];
      --  Keep every possible strip, including those overlapped by
      --  another path's wider band.
      Paint (Join_B + Spoke_B, Off_Strip);
      Paint (Join_B, Unchecked);
   end Prepare;
end Castle.Road_Bounds;
