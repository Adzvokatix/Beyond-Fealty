with Castle.Arable;

--  Drawn heights of worked ground, measured in sixteenths of a block.
--  A zero ridge leaves the vertex alone. The four incident columns must
--  all belong to the turned part of the strip, including on the return.
package Castle.Grading is
   subtype Lift is Natural range 0 .. 7;
   function Ridge (S : Castle.Arable.Strip; X, Y : Integer) return Lift;
   function Corner (A, B, C, D : Integer; Rise : Lift) return Integer;
   --  A .. D are the four floor heights in blocks. Zero denotes a
   --  missing floor. Return zero to keep a bank or a cut edge square.

   --  Four exposed floors. Return zero if a floor is missing, under
   --  water or more than one block above an edge neighbour.
   function Level
     (X, Y : Integer; Rise : Lift;
      Floor : not null access function (I, J : Integer) return Integer) return Integer;

   type Heights is array (0 .. 3) of Integer;
   --  SW, SE, NE, NW. Same SW to NE diagonal as the terrain shader.
   function At_Point (H : Heights; X, Y : Float) return Float;
end Castle.Grading;
