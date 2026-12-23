with System;
with Castle.Climate;
with Castle.Math;

--  A drawing cache, like figures. The main thread feeds it real movement.
--  No simulation, pathfinding or save operation reads it back.
package Castle.Snow_Trails is
   Max_Tiles : constant := 128;
   Samples_Per_M : constant := 16;

   type Walker is private;
   procedure Reset (W : out Walker);
   procedure Clear;
   procedure Focus_On (X, Y : Float);
   --  Retain nearby tracks first. Keep distant movement in the same
   --  bounded history but defer its transfers until the player visits.
   procedure Weather (Depths : Castle.Climate.Level_Depths);
   function Snowy return Boolean;
   --  Stop sampling while mounted or off the ground. The next position
   --  then starts a fresh walk. Surface returns the height of the actual
   --  floor in block rows or zero where no snow can take a print.
   procedure Move
     (W : in out Walker; Feet : Castle.Math.Vec3; On_Foot : Boolean;
      Surface : not null access function (X, Y, Near : Integer) return Natural);
   procedure Forget (X, Y : Integer);
   --  World edits invalidate just the affected block column.

   --  Each 25 cm column has one height and four rows of four wear bytes.
   --  Both the directory and the data use 32-bit words in the shader.
   Directory_Bytes : constant := 256 * 256 * 4;
   Tile_Bytes : constant := 32 * 32 * 5 * 4;
   Buffer_Bytes : constant := Directory_Bytes + Max_Tiles * Tile_Bytes;
   procedure Upload (Put : not null access procedure (Offset, Bytes : Natural; Data : System.Address));
   function Active_Tiles return Natural;
   function Pressure (X, Y, Surface_Row : Integer) return Natural;
   --  Read a sample in sixteenths of a metre for the renderer checks.
private
   type Walker is record
      Last : Castle.Math.Vec3;
      Known : Boolean := False;
      Left : Boolean := True;
      Until_Step : Float := 0.23;
   end record;
end Castle.Snow_Trails;
