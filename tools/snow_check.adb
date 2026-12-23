with Ada.Command_Line;
with Ada.Text_IO; use Ada.Text_IO;
with System;
with Castle.Dims;
with Castle.Snow_Trails; use Castle.Snow_Trails;

procedure Snow_Check is
   use type System.Address;
   W : Walker;
   Failed : Boolean := False;
   Calls, Bytes : Natural := 0;
   Ground : Natural := 64;
   Edge : Integer := Castle.Dims.Size_B;
   procedure Check (Ok : Boolean; Message : String) is
   begin
      Put_Line ((if Ok then "ok   " else "FAIL ") & Message);
      Failed := Failed or not Ok;
   end Check;
   function Floor_At (X, Y, Near : Integer) return Natural is
   begin
      pragma Assert (X in 0 .. Castle.Dims.Size_B - 1 and then Y in 0 .. Castle.Dims.Size_B - 1);
      return (if X < Edge and then abs (Near - Ground) < 2 then Ground else 0);
   end Floor_At;
   procedure At_X (X : Float; Y : Float := 7.918; Z : Float := 16.0; Walking : Boolean := True) is
   begin
      Move (W, (X, Y, Z), Walking, Floor_At'Access);
   end At_X;
   procedure Foot (X, Y : Float) is
   begin
      Reset (W);
      At_X (X - 0.23, Y - 0.082);
      At_X (X + 0.07, Y - 0.082);
   end Foot;
   procedure Copy (Offset, N : Natural; Data : System.Address) is
   begin
      if Offset + N > Buffer_Bytes or else N = 0 or else Offset mod 4 /= 0 or else Data = System.Null_Address then
         raise Program_Error with "snow buffer upload out of range";
      end if;
      Bytes := Bytes + N;
      Calls := Calls + 1;
   end Copy;
   procedure Flush is
   begin
      Calls := 0;
      Bytes := 0;
      Upload (Copy'Access);
   end Flush;
   Light : Natural;
begin
   Clear;
   Weather ([others => 0.18]);
   At_X (1.0);
   At_X (1.0);
   At_X (1.5, Walking => False);
   At_X (1.9);
   At_X (7.77);
   Check (Active_Tiles = 0, "arrival, idling, riding, dismount and teleport leave no prints");
   At_X (8.07);
   Check (Active_Tiles = 4 and then (for all X in 127 .. 128 => (for all Y in 127 .. 128 => Pressure (X, Y, 64) > 0)),
          "one sole straddles four chunks without a gap");
   Light := Pressure (128, 128, 64);
   Check (Light < 255 and then Pressure (128, 128, 65) = 0 and then Pressure (128, 128, 80) = 0,
          "first print has headroom and stays off the step and roof above it");
   Flush;
   Check (Bytes = Directory_Bytes + 4 * Tile_Bytes and then Calls = 5, "only allocated tiles are uploaded");
   Flush;
   Check (Calls = 0, "a still frame sends nothing");
   Foot (8.0, 8.0);
   Flush;
   Check (Pressure (128, 128, 64) > Light and then Calls = 4 and then Bytes < Tile_Bytes,
          "repeated traffic deepens the track with four small updates");
   for I in 1 .. 8 loop
      Foot (8.0, 8.0);
   end loop;
   Check (Pressure (128, 128, 64) = 255, "a worn path saturates");
   Weather ([others => 0.20]);
   Check (Pressure (128, 128, 64) = 191, "two centimetres of new snowfall refill a groove");
   Weather ([others => 0.15]);
   Check (Pressure (128, 128, 64) = 191, "melting never brings the old depth back");
   Forget (32, 32);
   Check (Pressure (128, 128, 64) = 0 and then Pressure (127, 128, 64) = 191,
          "a builder only clears the affected column");
   Weather ([others => 0.30]);
   Check (Active_Tiles = 0, "a heavy fall retires the covered tiles");
   Edge := 32;
   Foot (8.0, 8.0);
   Check (Pressure (127, 128, 64) > 0 and then Pressure (128, 128, 64) = 0, "prints stop at a covered threshold");
   Edge := Castle.Dims.Size_B;
   Ground := 71;
   Foot (10.0, 8.0);
   Check (Pressure (160, 128, 64) = 0, "floating and out-of-reach surfaces are skipped");
   Ground := 64;
   Weather ([others => 0.0]);
   Foot (8.0, 8.0);
   Check (not Snowy and then Active_Tiles = 0, "thaw clears all tracks and disables stamping");
   Weather ([1 => 0.0, 2 => 0.5, 3 => 0.5]);
   Foot (8.0, 8.0);
   Check (Active_Tiles = 0, "snow on the summit leaves the valley bare");
   Weather ([others => 0.08]);
   Foot (0.0, 0.0);
   Foot (2048.0, 2048.0);
   Check (Pressure (0, 0, 64) > 0 and then Pressure (32767, 32767, 64) > 0, "prints clip safely at the map edges");
   Clear;
   Weather ([others => 0.08]);
   Flush;
   for I in 0 .. Max_Tiles * 2 loop
      Foot (Float (I mod 64) * 8.0 + 4.0, Float (I / 64) * 8.0 + 4.0);
   end loop;
   Flush;
   Check (Active_Tiles = Max_Tiles and then Pressure (64, 64, 64) = 0 and then Pressure (64, 576, 64) > 0
          and then Bytes = Max_Tiles * (Tile_Bytes + 4) and then Bytes <= Buffer_Bytes,
          "a full cache retires the oldest prints and only publishes the surviving tiles");
   Clear;
   Flush;
   Check (Active_Tiles = 0 and then Bytes = Directory_Bytes, "reload drops the directory without a full data transfer");
   Weather ([others => 0.16]);
   Focus_On (12.0, 12.0);
   Foot (12.0, 12.0);
   Foot (600.0, 600.0);
   Flush;
   Check (Bytes = Tile_Bytes + 4 and then Pressure (9600, 9600, 64) > 0,
          "remote walks leave a history without uploading unseen ground");
   Focus_On (600.0, 600.0);
   Flush;
   Check (Bytes = 4 * (Tile_Bytes + 4), "visiting a distant trail uploads each of its four chunks");
   for I in 0 .. Max_Tiles + 1 loop
      Foot (Float (I) * 8.0 + 4.0, 100.0);
   end loop;
   Flush;
   Check (Pressure (9600, 9600, 64) > 0 and then Pressure (192, 192, 64) = 0 and then Bytes = 4,
          "remote walkers evict unobserved tracks before any nearby trail");
   if Failed then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Snow_Check;
