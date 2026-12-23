with Ada.Text_IO;
with Castle.Voxel_Mesh;

package body Castle.Figures is

   use Interfaces;

   --  A broad mat or a roll needs more than a box's usual nine
   --  quads per face. Subdivide every five texels (one land block)
   --  plus the two rounded margins. Both faces of an edge use the
   --  same division. Keep the 54-quad draw and reuse the same bone.
   type Grid is record
      Bits : U32 := 0;
      Extra : Natural := 0;
   end record;
   type Grids is array (Box_List'Range) of Grid;

   function Straw_Grid (B : Box) return Grid is
      Margin : constant Natural := (if Rounding (B) > 0.001 then 2 else 0);
      function Cuts (N : Positive) return Positive is ((N + 4) / 5 + Margin);
      X : constant Positive := Cuts (B.W);
      Y : constant Positive := Cuts (B.D);
      Z : constant Positive := Cuts (B.H);
      Faces : constant Positive := 2 * (X * Y + X * Z + Y * Z);
   begin
      if Integer'Max (X, Integer'Max (Y, Z)) > 31 then
         raise Program_Error with "thatch grid too wide";
      end if;
      return (Shift_Left (U32 (X), 8) or Shift_Left (U32 (Y), 13) or Shift_Left (U32 (Z), 18),
              (Faces - 1) / (Box_Vertices / 6));
   end Straw_Grid;

   type Look is record
      Used    : Boolean := False;
      Pending : Boolean := False;
      Casts   : Boolean := True;
      Thin    : Boolean := False;
      Count   : Natural := 0;
      Boxes   : Box_List;
      Straw   : Grids;
      Batches : Natural := 0;
      Skin    : Skin_Access;
   end record;

   Looks : array (Look_Id) of Look;
   Used_N : Natural := 0;

   function New_Look (R : Rig; Skin : Skin_Pixels; Casts : Boolean := True; Thin : Boolean := False;
                      Thatch : Boolean := False)
                      return Look_Id is
   begin
      for L in Look_Id loop
         if not Looks (L).Used then
            if Looks (L).Skin = null then
               Looks (L).Skin := new Skin_Pixels;
            end if;
            Looks (L).Skin.all := Skin;
            Looks (L).Casts := Casts;
            Looks (L).Thin := Thin;
            Looks (L).Count := R.Count;
            Looks (L).Boxes := R.Boxes;
            Looks (L).Batches := R.Count;
            for K in 1 .. R.Count loop
               Looks (L).Straw (K) := (if Thatch then Straw_Grid (R.Boxes (K)) else (others => <>));
               Looks (L).Batches := Looks (L).Batches + Looks (L).Straw (K).Extra;
            end loop;
            if Looks (L).Batches > Max_Boxes then
               raise Program_Error with "thatch does not fit one figure";
            end if;
            Looks (L).Used := True;
            Looks (L).Pending := True;
            Used_N := Used_N + 1;
            return L;
         end if;
      end loop;
      raise Program_Error with "no free figure look slot";
   end New_Look;

   procedure Free_Look (L : Look_Id) is
   begin
      if Looks (L).Used then
         Looks (L).Used := False;
         Looks (L).Pending := False;
         Used_N := Used_N - 1;
      end if;
   end Free_Look;

   function Looks_Used return Natural is (Used_N);

   procedure Begin_Frame is
   begin
      Bone_Count := 0;
      Box_Count := 0;
      Thatch_Extra := 0;
      Blob_Count := 0;
      Figure_Count := 0;
      Vox_List_Count := 0;
   end Begin_Frame;

   ---------------------------------------------------------- voxel looks

   type Quads_Access is access Castle.Voxel_Mesh.Quad_Array;
   type Vox_Look is record
      Used    : Boolean := False;
      Pending : Boolean := False;
      Drawn_N, Bytes_N : Natural := 0;
      Hands : Castle.Bodies.Voxels.Hand_Ranges;
      Quads   : Quads_Access;
      Bytes   : Bytes_Access;
      Parts   : Parts_Access;
      Pal     : Pal_Access;
   end record;
   Vox_Looks : array (Vox_Look_Id) of Vox_Look;
   Vox_Used_N : Natural := 0;
   List_Full_Said : Boolean := False;

   function New_Voxel_Look (V : Castle.Bodies.Voxels.Voxel_Look) return Vox_Look_Id is
   begin
      for L in Vox_Look_Id loop
         declare
            X : Vox_Look renames Vox_Looks (L);
         begin
            if not X.Used then
               if X.Quads = null then
                  X.Quads := new Castle.Voxel_Mesh.Quad_Array (1 .. Vox_Quads_Each);
                  X.Bytes := new Castle.Bodies.Voxels.Byte_Array (0 .. Vox_Bytes_Each - 1);
                  X.Parts := new Vox_Part_Table;
                  X.Pal := new Castle.Bodies.Voxels.Palette;
               end if;
               X.Drawn_N := V.Drawn_N;
               X.Hands := V.Hands;
               X.Bytes_N := V.Bytes_N;
               X.Quads (1 .. V.Drawn_N) := V.Drawn (1 .. V.Drawn_N);
               X.Bytes (0 .. V.Bytes_N - 1) := V.Bytes (0 .. V.Bytes_N - 1);
               X.Pal.all := V.Pal;
               for B in Bone loop
                  declare
                     P : Castle.Bodies.Voxels.Part_Place renames V.Parts (B);
                     K : constant Natural := 8 * Bone'Pos (B);
                  begin
                     X.Parts (K .. K + 7) :=
                       [U32 (P.Offset), U32 (P.Nx), U32 (P.Ny), U32 (P.Nz),
                        U32 (P.Ox + Vox_Bias), U32 (P.Oy + Vox_Bias), U32 (P.Oz + Vox_Bias), 0];
                  end;
               end loop;
               X.Used := True;
               X.Pending := True;
               Vox_Used_N := Vox_Used_N + 1;
               return L;
            end if;
         end;
      end loop;
      raise Program_Error with "no free voxel look slot";
   end New_Voxel_Look;

   procedure Free_Voxel_Look (L : Vox_Look_Id) is
   begin
      if Vox_Looks (L).Used then
         Vox_Looks (L).Used := False;
         Vox_Looks (L).Pending := False;
         Vox_Used_N := Vox_Used_N - 1;
      end if;
   end Free_Voxel_Look;

   function Voxel_Looks_Used return Natural is (Vox_Used_N);

   procedure Add_Bone (Fr : Frame) is
   begin
      Bones (Bone_Count) :=
        (F32 (Fr.X.X), F32 (Fr.X.Y), F32 (Fr.X.Z), F32 (Fr.O.X),
         F32 (Fr.Y.X), F32 (Fr.Y.Y), F32 (Fr.Y.Z), F32 (Fr.O.Y),
         F32 (Fr.Z.X), F32 (Fr.Z.Y), F32 (Fr.Z.Z), F32 (Fr.O.Z));
      Bone_Count := Bone_Count + 1;
   end Add_Bone;

   procedure Add_Box (L : Look_Id; K : Positive; Joint : Natural) is
      Bx : Box renames Looks (L).Boxes (K);
      G : Grid renames Looks (L).Straw (K);
   begin
      Boxes (Box_Count) :=
        (Lx => F32 (Bx.Lo.X), Ly => F32 (Bx.Lo.Y), Lz => F32 (Bx.Lo.Z), Round => F32 (Rounding (Bx)),
         Sx => F32 (Bx.Size.X), Sy => F32 (Bx.Size.Y), Sz => F32 (Bx.Size.Z), Taper => F32 (Bx.Taper),
         Bone_Index => U32 (Joint),
         Layer => U32 (L - 1) or G.Bits,
         Net => U32 (Bx.U) or Shift_Left (U32 (Bx.V), 16),
         Dims => U32 (Bx.W) or Shift_Left (U32 (Bx.D), 8) or Shift_Left (U32 (Bx.H), 16)
                 or (if Bx.Cutout then Shift_Left (1, 24) else 0)
                 or (if Bx.Glow then Shift_Left (1, 25) else 0)
                 or (if Looks (L).Casts then 0 else Shift_Left (1, 26))
                 or (if Looks (L).Thin then Shift_Left (1, 27) else 0));
      for J in 1 .. G.Extra loop
         declare
            Page : GPU_Box renames Boxes (Boxes'Last - Thatch_Extra);
         begin
            Page := Boxes (Box_Count);
            Page.Layer := Page.Layer or Shift_Left (U32 (J), 23);
            Thatch_Extra := Thatch_Extra + 1;
         end;
      end loop;
      Box_Count := Box_Count + 1;
   end Add_Box;

   procedure Add_Voxel (L : Vox_Look_Id; F : Frames; Closed : Grips := [others => False]) is
      package BV renames Castle.Bodies.Voxels;
      First : constant Natural := Bone_Count;
      X : Vox_Look renames Vox_Looks (L);
      Next : Positive := 1;
      Count : Natural := X.Drawn_N;
      procedure Emit (Last : Natural) is
      begin
         for K in Next .. Last loop
            Vox_List (Vox_List_Count) := (A => X.Quads (K).A, B => X.Quads (K).B, Bone_First => U32 (First),
                                          Look => U32 (L - 1));
            Vox_List_Count := Vox_List_Count + 1;
         end loop;
         Next := Last + 1;
      end Emit;
   begin
      if not X.Used or else Figure_Count = Max_Figures then
         return;
      end if;
      for Sd in Side loop
         declare
            H : BV.Hand_Range renames X.Hands (Sd);
         begin
            if H.First > 0 then
               Count := Count - (if Closed (Sd) then H.Closed - H.First else H.Last + 1 - H.Closed);
            end if;
         end;
      end loop;
      if Vox_List_Count + Count > Max_Vox_List then
         if not List_Full_Said then
            List_Full_Said := True;
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
                                  "figures: more than" & Max_Vox_List'Image & " voxel quads in a frame: some serfs left out");
         end if;
         return;
      end if;
      Figure_Count := Figure_Count + 1;
      for B in Bone loop
         Add_Bone (F (B));
      end loop;
      for Sd in Side loop
         declare
            H : BV.Hand_Range renames X.Hands (Sd);
         begin
            if H.First > 0 then
               Emit ((if Closed (Sd) then H.First else H.Closed) - 1);
               Next := (if Closed (Sd) then H.Closed else H.Last + 1);
            end if;
         end;
      end loop;
      Emit (X.Drawn_N);
   end Add_Voxel;

   procedure Next_Vox_Upload (U : out Vox_Upload; Found : out Boolean) is
   begin
      for K in Vox_Look_Id loop
         declare
            X : Vox_Look renames Vox_Looks (K);
         begin
            if X.Used and then X.Pending then
               X.Pending := False;
               U := (Look => K, Pal => X.Pal, Parts => X.Parts, Bytes => X.Bytes, Bytes_N => X.Bytes_N);
               Found := True;
               return;
            end if;
         end;
      end loop;
      U := (others => <>);
      Found := False;
   end Next_Vox_Upload;

   procedure Add (L : Look_Id; F : Frames) is
      First : constant Natural := Bone_Count;
   begin
      if not Looks (L).Used or else Figure_Count = Max_Figures then
         return;
      end if;
      Figure_Count := Figure_Count + 1;
      for B in Bone loop
         Add_Bone (F (B));
      end loop;
      for K in 1 .. Looks (L).Count loop
         declare
            Bx : Box renames Looks (L).Boxes (K);
         begin
            Add_Box (L, K, First + Bone'Pos (Bx.On));
         end;
      end loop;
   end Add;

   procedure Add_Rigid (L : Look_Id; Items : Placements) is
      N : constant Natural := Looks (L).Count;
      Left : Natural := 0;
   begin
      if not Looks (L).Used or else N = 0 then
         return;
      end if;
      for F of Items loop
         if Left = 0 then
            if Figure_Count = Max_Figures then
               return;
            end if;
            Figure_Count := Figure_Count + 1;
            Left := Natural'Min (Bones_Each, Max_Boxes / Looks (L).Batches);
         end if;
         Add_Bone (F);
         for K in 1 .. N loop
            Add_Box (L, K, Bone_Count - 1);
         end loop;
         Left := Left - 1;
      end loop;
   end Add_Rigid;

   procedure Add_Shadow (Ground : Vec3; Radius : Float) is
   begin
      if Blob_Count < Blobs'Length then
         Blobs (Blob_Count) := (F32 (Ground.X), F32 (Ground.Y), F32 (Ground.Z), F32 (Radius));
         Blob_Count := Blob_Count + 1;
      end if;
   end Add_Shadow;

   procedure Next_Upload (L : out Look_Id; Skin : out Skin_Access; Found : out Boolean) is
   begin
      for K in Look_Id loop
         if Looks (K).Used and then Looks (K).Pending then
            Looks (K).Pending := False;
            L := K;
            Skin := Looks (K).Skin;
            Found := True;
            return;
         end if;
      end loop;
      L := 1;
      Skin := null;
      Found := False;
   end Next_Upload;

end Castle.Figures;
