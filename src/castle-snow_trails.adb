with Ada.Numerics.Elementary_Functions;
with Interfaces; use Interfaces;
with Castle.Dims; use Castle.Dims;

package body Castle.Snow_Trails is
   package C renames Castle.Climate;
   use Castle.Math;
   use type C.Level_Depths;

   subtype Word is Unsigned_32;
   type Lines is array (0 .. 3) of Word;
   type Column is record
      Row : Word := 0;
      Wear : Lines := [others => 0];
   end record;
   type Patch is array (0 .. Chunk_B * Chunk_B - 1) of Column;
   type Pages is array (0 .. Chunks_XY * Chunks_XY - 1) of Word;
   pragma Compile_Time_Error (Column'Size /= 160 or Patch'Size /= Tile_Bytes * 8
                              or Pages'Size /= Directory_Bytes * 8, "snow shader layout");
   subtype Page is Natural range Pages'Range;
   subtype Slot is Positive range 1 .. Max_Tiles;
   type Tile is record
      Key : Page := 0;
      Nearby : Boolean := True;
      Touched : Unsigned_64 := 0;
      Data : Patch;
      First : Natural := Patch'Length;
      Last : Natural := 0;
   end record;

   Directory, Visible : Pages := [others => 0];
   Centre_X, Centre_Y : Integer := 0;
   Limited_View : Boolean := False;
   Tiles : array (Slot) of Tile;
   Touch : Unsigned_64 := 0;
   Total : Natural := 0;
   Full_Index : Boolean := True;
   Updated : array (1 .. Max_Tiles * 2) of Page;
   Pending : Natural := 0;
   Current : C.State;
   Has_Snow : Boolean := False;

   function Key (X, Y : Natural) return Page is (Y / Chunk_B * Chunks_XY + X / Chunk_B);
   function Cell (X, Y : Natural) return Natural is (Y mod Chunk_B * Chunk_B + X mod Chunk_B);
   function Active_Tiles return Natural is (Total);
   function Snowy return Boolean is (Has_Snow);

   --  Four chunks each way enclose the shader's 32 m falloff even
   --  at a corner. At most 81 slots can be protected at once.
   function Close (K : Page) return Boolean is
     (not Limited_View or else (abs (K mod Chunks_XY - Centre_X) <= 4 and then abs (K / Chunks_XY - Centre_Y) <= 4));

   procedure Focus_On (X, Y : Float) is
      I : constant Integer := Integer (Float'Floor (X / 8.0));
      J : constant Integer := Integer (Float'Floor (Y / 8.0));
   begin
      if not Limited_View or else I /= Centre_X or else J /= Centre_Y then
         Centre_X := I;
         Centre_Y := J;
         Limited_View := True;
         for T of Tiles loop
            T.Nearby := Close (T.Key);
         end loop;
      end if;
   end Focus_On;

   procedure Reset (W : out Walker) is
   begin
      W := (others => <>);
   end Reset;

   procedure Clear is
   begin
      for T of Tiles loop
         T.Touched := 0;
      end loop;
      Directory := [others => 0];
      Visible := [others => 0];
      Limited_View := False;
      Pending := 0;
      Full_Index := True;
      Total := 0;
      Has_Snow := False;
      Current.Snow := [others => 0.0];
   end Clear;

   procedure Publish (K : Page; I : Natural) is
   begin
      if Visible (K) = Word (I) then
         return;
      end if;
      Visible (K) := Word (I);
      if Pending = Updated'Length then
         Full_Index := True;
      elsif not Full_Index then
         Pending := Pending + 1;
         Updated (Pending) := K;
      end if;
   end Publish;

   procedure Retire (T : in out Tile) is
   begin
      Directory (T.Key) := 0;
      Publish (T.Key, 0);
      T.Touched := 0;
   end Retire;

   procedure Dirty (T : in out Tile; J : Natural) is
   begin
      T.First := Natural'Min (T.First, J);
      T.Last := Natural'Max (T.Last, J);
   end Dirty;

   function Use_Tile (K : Page) return Slot is
      I : Natural := Natural (Directory (K));
   begin
      if I = 0 then
         I := Slot'First;
         for J in Slot loop
            if Tiles (J).Touched = 0
              or else (not Tiles (J).Nearby and then Tiles (I).Nearby)
              or else (Tiles (J).Nearby = Tiles (I).Nearby and then Tiles (J).Touched < Tiles (I).Touched)
            then
               I := J;
            end if;
            exit when Tiles (I).Touched = 0;
         end loop;
         if Tiles (I).Touched = 0 then
            Total := Total + 1;
         else
            Retire (Tiles (I));
         end if;
         Directory (K) := Word (I);
         Tiles (I).Nearby := Close (K);
         Tiles (I).Key := K;
         Tiles (I).First := 0;
         Tiles (I).Last := Patch'Last;
         Tiles (I).Data := [others => <>];
      end if;
      Touch := Touch + 1;
      Tiles (I).Touched := Touch;
      return I;
   end Use_Tile;

   procedure Forget (X, Y : Integer) is
      I, J : Natural;
   begin
      if Total = 0 or else X not in 0 .. Size_B - 1 or else Y not in 0 .. Size_B - 1 then
         return;
      end if;
      I := Natural (Directory (Key (X, Y)));
      J := Cell (X, Y);
      if I > 0 and then Tiles (I).Data (J).Row > 0 then
         Tiles (I).Data (J) := (others => <>);
         Dirty (Tiles (I), J);
      end if;
   end Forget;

   function Pressure (X, Y, Surface_Row : Integer) return Natural is
      I : Natural;
   begin
      if X not in 0 .. Size_M * Samples_Per_M - 1 or else Y not in 0 .. Size_M * Samples_Per_M - 1 then
         return 0;
      end if;
      I := Natural (Directory (Key (X / 4, Y / 4)));
      if I = 0 then
         return 0;
      end if;
      declare
         P : Column renames Tiles (I).Data (Cell (X / 4, Y / 4));
      begin
         return (if Natural (P.Row) = Surface_Row then Natural (Shift_Right (P.Wear (Y mod 4), 8 * (X mod 4)) and 255)
                 else 0);
      end;
   end Pressure;

   --  Climate changes in quarter-hour steps. Only revisit marked columns
   --  when the cover changes. Resolve snowfall at their own altitude.
   procedure Weather (Depths : C.Level_Depths) is
      Before : constant C.State := Current;
   begin
      if Depths = Current.Snow then
         return;
      end if;
      if (for all D of Depths => D <= 0.0) then
         Clear;
         return;
      end if;
      Current.Snow := Depths;
      Has_Snow := True;
      for T of Tiles loop
         if T.Touched /= 0 then
            declare
               Any : Boolean := False;
            begin
               for J in T.Data'Range loop
                  if T.Data (J).Row /= 0 then
                     declare
                        P : Column renames T.Data (J);
                        Z : constant Float := Float (P.Row) * 0.25;
                        D : constant Float := C.Snow_At (Current, Z);
                        --  Compare absolute depths in 1/3200 m units so
                        --  a series of light falls adds up to a refill.
                        Fill : constant Integer := Integer (D * 3200.0) - Integer (C.Snow_At (Before, Z) * 3200.0);
                     begin
                        if D <= 0.0 or else Fill >= 255 then
                           P := (others => <>);
                           Dirty (T, J);
                        elsif Fill > 0 then
                           for Line of P.Wear loop
                              declare
                                 Was : constant Word := Line;
                              begin
                                 Line := 0;
                                 for B in 0 .. 3 loop
                                    declare
                                       V : constant Word := Shift_Right (Was, B * 8) and 255;
                                    begin
                                       if V > Word (Fill) then
                                          Line := Line or Shift_Left (V - Word (Fill), B * 8);
                                       end if;
                                    end;
                                 end loop;
                              end;
                           end loop;
                           if (for all Line of P.Wear => Line = 0) then
                              P.Row := 0;
                           end if;
                           Dirty (T, J);
                        end if;
                        Any := Any or else P.Row /= 0;
                     end;
                  end if;
               end loop;
               if not Any then
                  Retire (T);
                  Total := Total - 1;
               end if;
            end;
         end if;
      end loop;
   end Weather;

   procedure Move
     (W : in out Walker; Feet : Vec3; On_Foot : Boolean;
      Surface : not null access function (X, Y, Near : Integer) return Natural)
   is
      use Ada.Numerics.Elementary_Functions;
      D : constant Vec3 := Feet - W.Last;
      L : Float;

      procedure Stamp (Centre, Along : Vec3) is
         --  A narrow toe and heel with a low-pressure skirt. The latter
         --  takes repeated traffic to merge the steps into a track.
         F : constant Float := Float (Samples_Per_M);
         X0 : constant Integer := Integer (Float'Floor (Centre.X * F));
         Y0 : constant Integer := Integer (Float'Floor (Centre.Y * F));
         Near : constant Integer := Integer (Centre.Z * 4.0);
      begin
         for Y in Integer'Max (0, Y0 - 4) / 4 .. Integer'Min (Size_B - 1, (Y0 + 4) / 4) loop
            for X in Integer'Max (0, X0 - 4) / 4 .. Integer'Min (Size_B - 1, (X0 + 4) / 4) loop
               declare
                  H : constant Natural := Surface (X, Y, Near);
                  I : Natural := 0;
                  J : constant Natural := Cell (X, Y);
               begin
                  if H in 1 .. Height_B and then abs (H - Near) <= 1 and then C.Snow_At (Current, Float (H) * 0.25) > 0.0 then
                     for Sy in 0 .. 3 loop
                        for Sx in 0 .. 3 loop
                           declare
                              Dx : constant Float := (Float (4 * X + Sx) + 0.5) / F - Centre.X;
                              Dy : constant Float := (Float (4 * Y + Sy) + 0.5) / F - Centre.Y;
                              U : constant Float := Dx * Along.X + Dy * Along.Y;
                              V : constant Float := Dy * Along.X - Dx * Along.Y;
                              Toe : constant Float := 1.0 - ((U - 0.047) * 11.0) ** 2 - (V * 14.0) ** 2;
                              Heel : constant Float := 1.0 - ((U + 0.079) * 19.0) ** 2 - (V * 17.0) ** 2;
                              Skirt : constant Float := 1.0 - (U * 4.0) ** 2 - (V * 5.4) ** 2;
                              Force : constant Integer := Integer
                                (Float'Max (0.0, Skirt) * 17.0 + Float'Max (0.0, Float'Max (Toe, Heel)) * 154.0);
                           begin
                              if Force > 0 then
                                 if I = 0 then
                                    I := Use_Tile (Key (X, Y));
                                    if Tiles (I).Data (J).Row /= Word (H) then
                                       Tiles (I).Data (J) := (Word (H), [others => 0]);
                                    end if;
                                 end if;
                                 declare
                                    Line : Word renames Tiles (I).Data (J).Wear (Sy);
                                    V0 : constant Word := Shift_Right (Line, 8 * Sx) and 255;
                                 begin
                                    if V0 < 255 then
                                       Line := Line + Shift_Left (Word'Min (255 - V0, Word (Force)), 8 * Sx);
                                       Dirty (Tiles (I), J);
                                    end if;
                                 end;
                              end if;
                           end;
                        end loop;
                     end loop;
                  end if;
               end;
            end loop;
         end loop;
      end Stamp;
   begin
      if not Has_Snow or else not On_Foot then
         Reset (W);
         return;
      end if;
      --  Never draw a line from a load position or across a teleport.
      if not W.Known or else abs D.Z > 0.51 or else D.X ** 2 + D.Y ** 2 > 1.0 then
         W := (Last => Feet, Known => True, others => <>);
         return;
      end if;
      L := Sqrt (D.X ** 2 + D.Y ** 2);
      if L > 0.000_01 then
         declare
            A : constant Vec3 := D * (1.0 / L);
         begin
            while W.Until_Step <= L loop
               declare
                  Side : constant Float := (if W.Left then 0.082 else -0.082);
                  P : constant Vec3 := W.Last + A * W.Until_Step;
               begin
                  Stamp ((P.X - Side * A.Y, P.Y + Side * A.X, P.Z), A);
               end;
               W.Left := not W.Left;
               W.Until_Step := W.Until_Step + 0.51;
            end loop;
            W.Until_Step := W.Until_Step - L;
         end;
      end if;
      W.Last := Feet;
   end Move;

   procedure Upload (Put : not null access procedure (Offset, Bytes : Natural; Data : System.Address)) is
      Bytes : constant Positive := Column'Size / 8;
   begin
      for I in Slot loop
         if Tiles (I).Touched /= 0 and then Tiles (I).Nearby then
            Publish (Tiles (I).Key, I);
         end if;
      end loop;
      if Full_Index then
         Put (0, Directory_Bytes, Visible'Address);
      else
         for J in 1 .. Pending loop
            Put (Updated (J) * 4, 4, Visible (Updated (J))'Address);
         end loop;
      end if;
      Pending := 0;
      Full_Index := False;
      for I in Slot loop
         declare
            T : Tile renames Tiles (I);
         begin
            if T.Touched /= 0 and then T.Nearby and then T.First <= T.Last then
               Put (Directory_Bytes + (I - 1) * Tile_Bytes + T.First * Bytes,
                    (T.Last - T.First + 1) * Bytes, T.Data (T.First)'Address);
               T.First := Patch'Length;
               T.Last := 0;
            end if;
         end;
      end loop;
   end Upload;
end Castle.Snow_Trails;
