with Ada.Command_Line;
with Ada.Directories;
with Ada.Environment_Variables;
with Ada.Streams;            use Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Strings.Unbounded;  use Ada.Strings.Unbounded;
with Ada.Text_IO;            use Ada.Text_IO;
with Castle.Blocks;          use Castle.Blocks;
with Castle.Buildings;
with Castle.Chunks;          use Castle.Chunks;
with Ada.Calendar;
with Castle.Dims;
with Castle.Far;
with Castle.Fields;
with Castle.Flora;
with Castle.Geology;
with Castle.Arable;
with Castle.Grading;
with Castle.Lod;
with Castle.Textures;
with Castle.Edits;
with Castle.Hash;
with Castle.Maps;            use Castle.Maps;
with Castle.Math;
with Castle.Mesher;
with Castle.Saves;
with Castle.Streaming;
with Castle.Text;            use Castle.Text;
with Castle.Water;
with Castle.World_Blocks;
with Castle.Worldgen;
with Interfaces;

--  Checks editing and saving end to end, without a window: packed lookups
--  agree with the generator, workers rebuild stacks with their edits (deep
--  ones too), edits on a border reach the neighbour, meshes grow faces for
--  them, and saves come back exactly or are refused when damaged.
procedure Edit_Check is
   use type Castle.Edits.Rim_Access;
   use type Castle.Edits.Saved_Array;
   use type Castle.Hash.U64;
   use type Castle.Mesher.Quad_Access;

   W     : World;
   Work  : constant Stack_Work_Access := new Stack_Work;
   Fails : Natural := 0;
   CX    : constant := 148;                  --  under the default view
   CY    : constant := 136;

   procedure Check (Ok : Boolean; What : String) is
   begin
      Put_Line ((if Ok then "  ok    " else "  FAIL  ") & What);
      if not Ok then
         Fails := Fails + 1;
      end if;
   end Check;

   function Quads (M : Castle.Mesher.Mesh) return Natural is
     ((if M.Solid = null then 0 else M.Solid'Length) + (if M.Water = null then 0 else M.Water'Length));

   procedure Rebuild (M : out Castle.Mesher.Mesh; Gen : out Natural; Tx : Integer := CX; Ty : Integer := CY) is
      Rim : Castle.Edits.Rim_Access;
   begin
      Generate (W, Tx, Ty, Work.all);
      declare
         Old_Skin : constant Skin_Grid := Work.Skin;
      begin
         Castle.Edits.Apply (Tx, Ty, Work, Gen, Rim);
         Deepen (W, Tx, Ty, Work.all, Old_Skin);
      end;
      Castle.Mesher.Build (W, Tx, Ty, Work.all, M, Rim);
      Castle.Edits.Free (Rim);
   end Rebuild;

   Zt : Integer := 0;                       --  top solid block of column (10, 12)
   Bx : constant Integer := CX * 32 + 10;
   By : constant Integer := CY * 32 + 12;
   Clean : Castle.Mesher.Mesh;
   Gen   : Natural;
begin
   Castle.Worldgen.Create (Castle.Hash.U64 (1), W, Report => False);
   Put_Line ("editing and saves, seed 1, stack" & CX'Image & "," & CY'Image);

   --  1. The packed copy reads back what the generator made.
   Rebuild (Clean, Gen);
   declare
      S         : Chunk_Stack_Access := new Chunk_Stack;
      Bad, Seen : Natural := 0;
   begin
      Pack (Work.all, S.all);
      for X in 0 .. 31 loop
         for Y in 0 .. 31 loop
            for Z in Work.Skin (X / 4, Y / 4) * 4 .. Work.Air_From + 8 loop
               Seen := Seen + 1;
               if Block_In (S.all, X, Y, Z) /= Work.G (X, Y, Z) then
                  Bad := Bad + 1;
               end if;
            end loop;
         end loop;
      end loop;
      Check (Bad = 0, "packed stack reads back all" & Seen'Image & " blocks from the skin up");
      declare
         use Castle.Mesher;
         Bare : Mesh;
         Faces : Natural := 0;
      begin
         for Q of Clean.Solid.all loop
            if Is_Half_Block (Q.W0) then
               Faces := Faces + 1;
            end if;
         end loop;
         Half_Blocks := False;
         Rebuild (Bare, Gen);
         Half_Blocks := True;
         for X in 0 .. 31 loop
            for Y in 0 .. 31 loop
               for Z in Work.Skin (X / 4, Y / 4) * 4 .. Work.Air_From + 8 loop
                  if Block_In (S.all, X, Y, Z) /= Work.G (X, Y, Z) then
                     Bad := Bad + 1;
                  end if;
               end loop;
            end loop;
         end loop;
         Check (Bad = 0 and then Faces > 0 and then (for all Q of Bare.Solid.all => not Is_Half_Block (Q.W0))
                and then Castle.Edits.Count = 0,
                "natural contours add" & Faces'Image & " half faces with all" & Seen'Image & " generated blocks unchanged");
         Castle.Mesher.Free (Bare);
      end;
      Free (S);
   end;
   for Z in reverse 0 .. Work.Air_From loop
      if Class_Of (Work.G (10, 12, Z).Mat) = Solid then
         Zt := Z;
         exit;
      end if;
   end loop;

   --  A diagonally drawn frame can share blueprint coordinates with a hill.
   declare
      use type Interfaces.Unsigned_32;
      M : Castle.Mesher.Mesh;
      G0 : constant Natural := Castle.Edits.Generation (CX, CY);
      Ground : constant Block := Work.G (10, 12, Zt);
      Timber : constant Block := (Log, 0);
      Found : Boolean;
   begin
      Castle.Edits.Set_Frame (Bx, By, Zt, Timber);
      Rebuild (M, Gen);
      Check (Gen > G0 and then Castle.Edits.Count = 0 and then Work.G (10, 12, Zt) = Ground
             and then Castle.Edits.Frame_At (Bx, By, Zt) = Timber and then Quads (M) = Quads (Clean),
             "a timber in the hillside leaves terrain and saved edits alone");
      Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
      Check (Quads (M) = Quads (Clean) + 6 and then M.Cast = Clean.Cast + 6,
             "the timber has all six faces and casts shadows even inside solid ground");
      Check (M.Solid /= null and then M.Solid'Length >= 6
             and then (for all I in M.Solid'Range =>
                         ((M.Solid (I).W1 and Castle.Mesher.Frame_Bit) /= 0) = (I <= 6)),
             "only the six frame faces turn with the house");
      Castle.Mesher.Free (M);
      Rebuild (M, Gen);
      Castle.Edits.Apply_Frame (CX, CY, Work, Alone => False, Found => Found);
      Check (Found and then Work.G (10, 12, Zt) = Timber, "the distant stack sees the frame too");
      Castle.Edits.Set_Frame (Bx, By, Zt, Air_Block);
      Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
      Check (Quads (M) = Quads (Clean) and then Castle.Edits.Frame_At (Bx, By, Zt) = Air_Block,
             "dismantling the timber leaves the hillside intact");
      Castle.Mesher.Free (M);
      Castle.Edits.Set_Frame (Bx, By, Zt, Timber);
      Castle.Edits.Clear;
      Check (Castle.Edits.Frame_At (Bx, By, Zt) = Air_Block, "changing worlds clears the frame");
   end;

   --  Removing a tie beam in the shader must leave the wall plate
   --  continuous. Check the actual merged quads, including a plate
   --  cut off at a chunk boundary. Keep the tie's interior faces culled.
   declare
      use Interfaces;
      Caps, Hidden : Natural := 0;
   begin
      for Face in 0 .. 3 loop
         for Border in Boolean loop
            declare
               M : Castle.Mesher.Mesh;
               S : constant Integer := (if Face mod 2 = 0 then 1 else -1);
               Mid : constant Integer := (if Border then 0 else 12);
               procedure Timber (Depth, Along : Integer) is
                  X : constant Integer := (if Face < 2 then 10 + S * Depth else Along);
                  Y : constant Integer := (if Face < 2 then Along else 10 + S * Depth);
               begin
                  Castle.Edits.Set_Frame (CX * 32 + X, CY * 32 + Y, Zt, (Log, 0));
               end Timber;
            begin
               for J in Integer'Max (0, Mid - 2) .. Mid + 2 loop
                  Timber (0, J);
               end loop;
               for D in 1 .. 3 loop
                  Timber (D, Mid);
               end loop;
               Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
               for Q of M.Solid.all loop
                  declare
                     X : constant Integer := Integer (Q.W0 and 31);
                     Y : constant Integer := Integer (Shift_Right (Q.W0, 5) and 31);
                     Z : constant Integer := Integer (Shift_Right (Q.W0, 10) and 1023);
                     Last : constant Integer := Integer (Shift_Right (Q.W0, 20) and 31);
                     U : constant Integer := (if Face < 2 then Y else X);
                     D : constant Integer := S * ((if Face < 2 then X else Y) - 10);
                  begin
                     if Integer (Shift_Right (Q.W0, 25) and 7) = Face and then Z = Zt
                       and then Mid in U .. U + Last
                     then
                        if D = 0 then
                           Caps := Caps + 1;
                        elsif D in 1 .. 2 then
                           Hidden := Hidden + 1;
                        end if;
                     end if;
                  end;
               end loop;
               Castle.Mesher.Free (M);
               Castle.Edits.Clear;
            end;
         end loop;
      end loop;
      Check (Caps = 8 and then Hidden = 0, "exposed wall plates behind roof ties" & Caps'Image
             & " of 8, extra faces inside ties" & Hidden'Image);
   end;

   --  At the edge of a stack the adjoining thatch may not be resident.
   --  Read the submitted top and underside independently of the mesher.
   declare
      use Interfaces;
      Good : Boolean := True;
      Faces : Natural := 0;
   begin
      for Falls in 0 .. 3 loop
         for High in Boolean loop
            for Below in Boolean loop
               declare
                  M : Castle.Mesher.Mesh;
                  State : constant Natural := Dressed + Bay_Verge + Falls + (if High then Verge_Hi else Verge_Lo)
                    + (if Below then Under else 0);
                  Edge : constant Natural := (if High then 31 else 0);
               begin
                  Castle.Edits.Set_Frame (CX * 32 + (if Falls < 2 then 12 else Edge),
                                          CY * 32 + (if Falls < 2 then Edge else 12), Zt,
                                          (Thatch, Unsigned_8 (State)));
                  Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
                  for Q of M.Solid.all loop
                     if (Shift_Right (Q.W0, 25) and 7) = (if Below then 5 else 4) then
                        Faces := Faces + 1;
                        Good := Good and (Q.W0 and Castle.Mesher.Slope_Bit) /= 0;
                        for I in 0 .. 3 loop
                           declare
                              X : constant Boolean := I in 1 | 2;
                              Y : constant Boolean := I >= 2;
                              Uphill : constant Boolean := (if Falls < 2 then X else Y) = (Falls mod 2 = 1);
                              Verge : constant Boolean := (if Falls < 2 then Y else X) = High;
                              Pull : constant Natural := (if High then 2 else 1);
                              Along : constant Natural := (if Uphill then 3 else 0);
                              Expected : constant Natural := (if Uphill then 16 else 0)
                                + (if not Verge then 0 elsif Falls < 2 then 4 * Pull + Along else Pull + 4 * Along);
                              Packed : constant Unsigned_32 := Shift_Right (Q.W1, 16) or Shift_Left (Q.W1 and 255, 16);
                           begin
                              Good := Good and (Shift_Right (Packed, I * 6) and 63) = Unsigned_32 (Expected);
                           end;
                        end loop;
                     end if;
                  end loop;
                  Castle.Mesher.Free (M);
                  Castle.Edits.Clear;
               end;
            end loop;
         end loop;
      end loop;
      Check (Good and Faces = 16, "a bay verge widens uphill on both faces in all four directions across stack edges");
   end;

   --  A plate over a recessed wall. The two sloping faces must meet
   --  the final wedge, and the post's return has to remain visible.
   declare
      use Interfaces;
      Good : Boolean := True;
      Base : constant Natural := Zt + 12;
   begin
      for Along_X in Boolean loop
         declare
            M : Castle.Mesher.Mesh;
            Dx : constant Integer := Boolean'Pos (Along_X);
            Dy : constant Integer := 1 - Dx;
            Face : constant Integer := 2 * Dx;
            Panels, Braces : Natural := 0;
            Reveal : Boolean := False;
         begin
            for K in 0 .. 3 loop
               for J in 0 .. 2 loop
                  Castle.Edits.Set_Frame (Bx + Dx * K, By + Dy * K, Base + J,
                    (if K = 0 then (Log, 0) else (Daub, (if Along_X then Panel_Y else Panel_X))));
               end loop;
               Castle.Edits.Set_Frame (Bx + Dx * K, By + Dy * K, Base + 3,
                 (Log, (if K = 0 then 0 else Unsigned_8 ((4 - K) * Knee_Step + 1 + 2 * Dy))));
            end loop;
            Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
            for Q of M.Solid.all loop
               declare
                  Side : constant Integer := Integer (Shift_Right (Q.W0, 25) and 7);
                  Z : constant Integer := Integer (Shift_Right (Q.W0, 10) and 1023);
                  Packed : constant Unsigned_32 := Shift_Right (Q.W1, 16) or Shift_Left (Q.W1 and 255, 16);
               begin
                  if Side = 2 - Face and then Z = Base and then (Q.W0 and Castle.Mesher.Slope_Bit) = 0 then
                     Reveal := True;
                  elsif Side = Face and then (Q.W0 and Castle.Mesher.Slope_Bit) /= 0 then
                     if (Shift_Right (Q.W1, 8) and 127) = Material'Pos (Log) then
                        Braces := Braces + 1;
                        Good := Good and Packed = (if Z = Base + 2 then 16 * 64 else 16 * (64 + 64 ** 2));
                     else
                        Panels := Panels + 1;
                        Good := Good and Packed = (if Along_X then 8 else 2) * (1 + 64 + 64 ** 2 + 64 ** 3);
                     end if;
                  end if;
               end;
            end loop;
            Good := Good and Panels = 9 and Braces = 3 and Reveal;
            Castle.Mesher.Free (M);
            Castle.Edits.Clear;
         end;
      end loop;
      Check (Good, "the wall panel sits behind the post and a continuous knee brace meets the plate on either axis");
   end;

   --  Check the plans actually issued to builders. The rendered turn
   --  follows construction, so cuts must be in the original frame.
   declare
      use Castle.Buildings;
      Good : Boolean := Stalls_Design = Stalls_Design (2);
      procedure Inspect (Plan : House; Turn : Integer) is
         H : House := Plan;
         Braces, Ends, Panels, Mouths, Kings : Natural := 0;
         procedure Read_Block (X, Y, Z : Integer; M : Material; S : Stage; State : Natural) is
            U : constant Integer := X * H.Ux + Y * H.Uy;
            V : constant Integer := X * H.Vx + Y * H.Vy;
            Span_X : constant Boolean := (if H.Ridge_Along_U then H.Vx else H.Ux) /= 0;
         begin
            if H.Parts > 2 and then S = Trim and then M = Log and then Z = H.Wall_H
              and then U = (H.W - 1) / 2 and then V in 1 .. H.D - 2
            then
               Good := Good and (for some K in 1 .. H.Parts => H.Part_V (K) = V);
               Kings := Kings + 1;
            end if;
            if S = Trim and then M = Log and then State >= Knee_Step and then State < Under then
               Good := Good and Z = H.Wall_H - 1 and ((State mod 4 >= 2) = Span_X);
               Braces := Braces + 1;
            elsif S = Trim and then M = Log and then State mod 16 >= Rafter_Cut then
               Good := Good and Z >= H.Wall_H and ((State mod 4 < 2) = Span_X);
               Ends := Ends + 1;
            elsif S = Walls and then M in Plank | Daub and then State in Panel_X | Panel_Y then
               Panels := Panels + 1;
            elsif S = Walls and then M = Air and then H.Parts > 0 and then U = H.W - 1 and then V > Stall_B then
               Mouths := Mouths + 1;
            end if;
         end Read_Block;
         procedure Assemble is new Blueprint (Read_Block);
      begin
         H.Truss := True;
         H.Full := True;
         H.Sill := True;
         H.Turn := Turn;
         H.Ux := Boolean'Pos (Turn = 0);
         H.Uy := Turn;
         H.Vx := -Turn;
         H.Vy := H.Ux;
         Assemble (H);
         Good := Good and Braces >= 2 and Ends >= 4 and Panels > 0;
         if H.Parts > 0 then
            Good := Good and Mouths = (H.Parts * (Stall_B - 1) - 1) * Shelter_Door_H_B;
            if H.Parts > 2 then
               Good := Good and Kings = H.Parts;
            end if;
         end if;
      end Inspect;
   begin
      for Turn in -1 .. 1 loop
         Inspect (Design (1), Turn);
         Inspect (Design (3, Lumber_Camp => True, With_Bay => True), Turn);
         Inspect (Storehouse_Design (Store_W_New_B, Store_D_New_B), Turn);
         for Count in 1 .. Max_Stalls loop
            declare
               H : constant House := Stalls_Design (Count);
            begin
               Good := Good and H.D = (Count + 1) * Stall_B and H.Open_N = Count + 2 and H.Parts = Count
                 and (for all J in 1 .. Count => H.Part_V (J) = J * Stall_B);
               Inspect (H, Turn);
            end;
         end loop;
      end loop;
      Check (Good, "fitted frames for straight and turned hovels, storehouse and one to five open stalls");
   end;

   --  Look squarely at the four adjoining pieces of a gable. Both
   --  triangles and the two panels must meet at exactly the same heights.
   declare
      procedure Fit (Panel : Material) is
         use Interfaces;
         type Heights is array (0 .. 3, 0 .. 3) of Integer;
         Expected : Heights := [[0, 0, 2, 1], [1, 2, 2, 2], [2, 2, 3, 2], [2, 3, 4, 4]];
         Base : constant Natural := Zt + 12;
      begin
         for Finished in Boolean loop
            declare
               M : Castle.Mesher.Mesh;
               Seen : Heights := [others => [others => -1]];
            begin
               for Row in 0 .. 3 loop
                  Castle.Edits.Set_Frame (Bx, By, Base + Row,
                    (Mat => (if Row in 1 .. 2 then Log else Panel),
                     State => Rafter_Cut + 3 + (if Row < 2 then Under else 0)
                       + (if Row = 3 and then Finished then Dressed else 0)));
               end loop;
               Castle.Mesher.Add_Frame (W, CX, CY, Work, M);
               for Q of M.Solid.all loop
                  if (Shift_Right (Q.W0, 25) and 7) = 0 and then (Q.W0 and Castle.Mesher.Slope_Bit) /= 0 then
                     declare
                        Row : constant Natural := Natural (Shift_Right (Q.W0, 10) and 1023) - Base;
                        Packed : constant Unsigned_32 := Shift_Right (Q.W1, 16) or Shift_Left (Q.W1 and 255, 16);
                     begin
                        for I in 0 .. 3 loop
                           Seen (Row, I) := Row + I / 2
                             + (case Shift_Right (Packed, I * 6 + 4) and 3 is
                                   when 0 => 0, when 1 => 1, when 2 => -1, when others => -100);
                        end loop;
                     end;
                  end if;
               end loop;
               if Finished then
                  Expected (3, 2) := 5;
               end if;
               Check (Seen = Expected, Panel'Image & " meets the seated rafter " & (if Finished then "after" else "before")
                      & " dressing the thatch");
               Castle.Mesher.Free (M);
               Castle.Edits.Clear;
            end;
         end loop;
      end Fit;
   begin
      Fit (Plank);
      Fit (Daub);
   end;

   declare
      use Interfaces;
      Base : constant Natural := Work.Air_From + 8;
      M : Castle.Mesher.Mesh;
      Stem, Crown_Faces : Natural := 0;
      Good : Boolean := True;
   begin
      Castle.Edits.Set (Bx, By, Base, (Log, Young_Apple));
      Castle.Edits.Set (Bx, By, Base + 1, (Apple_Leaves, Young_Apple));
      Rebuild (M, Gen);
      for Q of M.Solid.all loop
         if Natural (Shift_Right (Q.W0, 10) and 1023) >= Base then
            declare
               K : constant Natural := Natural (Shift_Right (Q.W1, 8) and 127);
               Codes : constant Unsigned_32 := Shift_Right (Q.W1, 16) or Shift_Left (Q.W1 and 255, 16);
            begin
               if K = Material'Pos (Log) then
                  Stem := Stem + 1;
                  Good := Good and then (Q.W0 and Castle.Mesher.Slope_Bit) /= 0 and then
                    (for all J in 0 .. 3 => (Shift_Right (Codes, 6 * J) and 63) in 5 | 6 | 9 | 10);
               elsif K = Material'Pos (Leaves) then
                  Crown_Faces := Crown_Faces + 1;
               end if;
            end;
         end if;
      end loop;
      Check (Good and then Stem = 6 and then Crown_Faces = 5 and then Work.G (10, 12, Base + 1).Mat = Apple_Leaves,
             "a young apple has a half-width stem and plain foliage, still an apple in the world");
      Castle.Mesher.Free (M);
      Castle.Edits.Clear;
   end;

   --  Four notches at the four corners of the same stack. Both
   --  neighbours and the backing are in other stacks. The open column
   --  owns one vertical face per course and a single triangular cap.
   declare
      use Interfaces;
      use Castle.Mesher;
      Base : constant Integer := Work.Air_From + 8;
      M : Mesh;
      type Sample is record
         X, Y, Dx, Dy, Rows : Integer;
         Kind : Material;
      end record;
      Cases : constant array (1 .. 10) of Sample :=
        [(0, 0, -1, -1, 2, Fieldstone), (31, 0, 1, -1, 2, Fieldstone),
         (0, 31, -1, 1, 2, Fieldstone), (31, 31, 1, 1, 2, Fieldstone),
         (7, 7, 1, 1, 1, Dirt), (7, 17, 1, -1, 1, Footpath),
         (17, 7, 1, 1, 1, Fieldstone), (17, 17, 1, 1, 1, Fieldstone),
         (17, 25, 1, 1, 1, Fieldstone), (7, 25, 1, 1, 1, Fieldstone)];
      type Tallies is array (Cases'Range) of Natural;
      Sides, Caps : Tallies := [others => 0];
      Joined : Natural := 0;
      Correct : Boolean := True;
      procedure Set (X, Y, Z : Integer; K : Material) is
      begin
         Castle.Edits.Set (CX * 32 + X, CY * 32 + Y, Z, (Mat => K, State => 0));
      end Set;
   begin
      for K in Cases'Range loop
         declare
            C : Sample renames Cases (K);
         begin
            if K /= 10 then
               Set (C.X, C.Y, Base - 1, Dirt);
            end if;
            for Z in Base .. Base + C.Rows - 1 loop
               Set (C.X + C.Dx, C.Y, Z, C.Kind);
               Set (C.X, C.Y + C.Dy, Z, C.Kind);
               Set (C.X + C.Dx, C.Y + C.Dy, Z, C.Kind);
            end loop;
         end;
      end loop;
      Set (18, 6, Base, Fieldstone);       --  square return
      Set (16, 8, Base, Fieldstone);
      Set (16, 17, Base, Fieldstone);      --  narrow opening
      Set (17, 25, Base, Water);
      Rebuild (M, Gen);
      for Q of M.Solid.all loop
         if Is_Grade (Q.W0) and then (Shift_Right (Q.W0, 25) and 7) = 4 then
            declare
               X : constant Integer := Integer (Q.W0 and 31);
               Y : constant Integer := Integer (Shift_Right (Q.W0, 5) and 31);
               Z : constant Integer := Integer (Shift_Right (Q.W0, 10) and 1023);
               Bits : constant Unsigned_32 := (Q.W1 and 255) or (Shift_Right (Q.W1, 8) and 16#FFFF00#);
               Corner : constant Natural := (if Y = 16 then (if X = 7 then 2 else 3) elsif X = 7 then 1 else 0);
            begin
               if X in 7 .. 8 and then Y in 16 .. 17 then
                  Joined := Joined + 1;
                  Correct := Correct and then 16 * (Z - Base + 1) + Integer (Shift_Right (Bits, 6 * Corner) and 63) - 32 = 12;
               end if;
            end;
         elsif Is_Half_Block (Q.W0) then
            declare
               X : constant Integer := Integer (Q.W0 and 31);
               Y : constant Integer := Integer (Shift_Right (Q.W0, 5) and 31);
               Z : constant Integer := Integer (Shift_Right (Q.W0, 10) and 1023);
               Face : constant Integer := Integer (Shift_Right (Q.W0, 25) and 7);
               Corner : constant Integer := Integer (Shift_Right (Q.W0, 20) and 3);
            begin
               for K in Cases'Range loop
                  declare
                     C : Sample renames Cases (K);
                  begin
                     if X = C.X and then Y = C.Y and then Z >= Base then
                        Correct := Correct and then Z in Base .. Base + C.Rows - 1
                          and then Work.G (X, Y, Z) = Air_Block
                          and then Integer (Shift_Right (Q.W1, 8) and 127) = Material'Pos (C.Kind)
                          and then Corner = Boolean'Pos (C.Dx > 0) + 2 * Boolean'Pos (C.Dy > 0);
                        if Face = 0 then
                           Sides (K) := Sides (K) + 1;
                        elsif Face = 4 and then Z = Base + C.Rows - 1 then
                           Caps (K) := Caps (K) + 1;
                        else
                           Correct := False;
                        end if;
                     end if;
                  end;
               end loop;
            end;
         end if;
      end loop;
      Check (Correct and then (for all K in 1 .. 4 => Sides (K) = 2 and then Caps (K) = 1),
             "half blocks face all four ways across stack seams and leave their cells open");
      Check (Sides (5) = 1 and then Caps (5) = 1, "worked soil away from a path gets one diagonal side and a cap");
      Check (Correct and then Joined = 4 and then Sides (6) + Caps (6) = 0,
             "three raised path blocks and their earth shoulder share one grade without a wedge on top");
      Check ((for all K in 7 .. 10 => Sides (K) + Caps (K) = 0),
             "keep square corners, openings, water and unsupported gaps clear");
      Castle.Mesher.Free (M);
      Half_Blocks := False;
      Rebuild (M, Gen);
      Check ((for all Q of M.Solid.all => not Is_Half_Block (Q.W0)),
             "the same ground with half blocks off has square faces only");
      Half_Blocks := True;
      Castle.Mesher.Free (M);
      Castle.Edits.Clear;
   end;

   declare
      use Interfaces;
      use Castle.Mesher;
      package A renames Castle.Arable;
      package G renames Castle.Grading;
      M : Mesh;
      Base : constant Integer := Work.Air_From + 10;
      X0 : constant Integer := (CX + 1) * 32;
      Y0 : constant Integer := (CY + 1) * 32;
      S : A.Strip := (Centre => (Float (X0) * 0.25, Float (Y0) * 0.25, Float (Base) * 0.25), others => <>);
      Shared, Path, Pair, Thin, Crossing : Natural := 0;
      Ok : Boolean := True;
      procedure Set (X, Y, Z : Integer; K : Material) is
      begin
         Castle.Edits.Set (X0 + X, Y0 + Y, Z, (Mat => K, State => 0));
      end Set;
   begin
      declare
         --  Seed 1, first vegetable strip. The twenty centres on
         --  X + Y = 1658 m used to fall between the two strokes.
         Bed : A.Strip := (Centre => (812.154_419, 840.188_721, 22.0), Way => 5, Bays => 4, others => <>);
         Covered : Boolean := True;
      begin
         for I in 0 .. 19 loop
            declare
               X : constant Float := Float (3250 + I) * 0.25 + 0.125;
               Y : constant Float := Float (3381 - I) * 0.25 + 0.125;
               K : constant Natural := A.Patch_At (Bed, (X, Y, Bed.Centre.Z));
               P : constant Castle.Math.Vec3 := A.Row_Centre (Bed, K);
            begin
               Covered := Covered and then K < A.Area (Bed) and then A.Section (Bed, K) = 1
                 and then abs (X - P.X) < 0.75 and then abs (Y - P.Y) < 0.75;
            end;
         end loop;
         for Way in A.Bearing loop
            Bed.Way := Way;
            for Bays in A.Bay_Count loop
               Bed.Bays := Bays;
               for K in 0 .. A.Area (Bed) - 1 loop
                  Covered := Covered and then A.Patch_At (Bed, A.Row_Centre (Bed, K)) = K;
               end loop;
            end loop;
         end loop;
         Check (Covered, "each metre owns its centre on both passes and the diagonal between two sections is worked");
      end;
      for Way in A.Bearing loop
         S.Way := Way;
         S.Bed.Turned := 1;
         Ok := Ok and then G.Ridge (S, X0, Y0) = 0;
         S.Bed.Turned := A.Area (S);
         Ok := Ok and then G.Ridge (S, X0, Y0) >= 6
           and then G.Ridge (S, X0 + 40, Y0) = 0;
      end loop;
      Check (Ok and then G.Corner (4, 4, 5, 5, 6) = 78 and then G.Corner (4, 4, 5, 6, 6) = 0
             and then G.Corner (4, 0, 4, 4, 0) = 0,
             "grade only turned land on all eight bearings, stop at gaps and tall drops");
      Check (G.Corner (75, 76, 77, 76, 0) = 76 * 16
             and then G.Corner (76, 75, 76, 77, 7) = 76 * 16 + 7
             and then G.Corner (75, 77, 77, 75, 0) = 0,
             "diagonal ramps meet through two levels while sheer drops stay square");
      Check (G.At_Point ([64, 80, 96, 64], 0.75, 0.25) = 1.25
             and then G.At_Point ([64, 80, 96, 64], 0.25, 0.75) = 1.125,
             "plants on both sides of a furrow sit on the terrain triangles");
      for X in -3 .. 2 loop
         for Y in -3 .. 2 loop
            Set (X, Y, Base + Boolean'Pos (X < 0), Dirt);
            Set (X - 16, Y - 16, Base + Boolean'Pos (X < 0), Footpath);
            Castle.Edits.Set_Ridge (X0 + X, Y0 + Y, 6);
         end loop;
      end loop;
      --  An old missed column with tall grass, right at four stacks.
      Set (0, 0, Base, Grass);
      Set (0, 0, Base + 1, Tall_Grass);
      Set (1, 1, Base, Footpath);  --  a later path through the bed
      Set (-9, -9, Base, Grass);
      Set (-8, -9, Base, Fieldstone);
      Set (-9, -8, Base, Fieldstone);
      Set (-8, -8, Base, Dirt);
      --  One diagonal course along the edge of the soil. Air beyond.
      for A in -1 .. 1 loop
         Set (-6 + A, -20 - A, Base, Dirt);
      end loop;
      for H in Base - 1 .. Base loop
         Set (-5, -20, H, Fieldstone);
         Set (-6, -19, H, Fieldstone);
      end loop;
      for I in 0 .. 1 loop
         for J in 0 .. 1 loop
            Rebuild (M, Gen, CX + I, CY + J);
            for Q of M.Solid.all loop
               declare
                  X : constant Integer := Integer (Q.W0 and 31) + 32 * (I - 1);
                  Y : constant Integer := Integer (Shift_Right (Q.W0, 5) and 31) + 32 * (J - 1);
                  Z : constant Integer := Integer (Shift_Right (Q.W0, 10) and 1023);
                  Face : constant Integer := Integer (Shift_Right (Q.W0, 25) and 7);
                  K : constant Natural := Integer (Shift_Right (Q.W1, 8) and 127);
                  Bits : constant Unsigned_32 := (Q.W1 and 255) or Shift_Left (Shift_Right (Q.W1, 16), 8);
                  function Height (C : Natural) return Integer is
                    (16 * (Z - Base) + Integer (Shift_Right (Bits, 6 * C) and 63) - 32);
               begin
                  if X = 0 and then Y = 0 and then Z >= Base then
                     Ok := Ok and then K = Material'Pos (Dirt)
                       and then Work.G (0, 0, Base).Mat = Grass and then Work.G (0, 0, Base + 1).Mat = Tall_Grass;
                  elsif X = 1 and then Y = 1 and then Z = Base and then Face = 4 then
                     Crossing := Crossing + 1;
                     Ok := Ok and then not Is_Grade (Q.W0) and then K = Material'Pos (Footpath);
                  end if;
                  if Is_Grade (Q.W0) and then Face = 4 then
                     if X in -1 .. 0 and then Y in -1 .. 0 then
                        Shared := Shared + 1;
                        Ok := Ok and then K = Material'Pos (Dirt)
                          and then Height (if X < 0 then (if Y < 0 then 2 else 1)
                                           else (if Y < 0 then 3 else 0)) = 14;
                     elsif Y = -16 and then X in -17 .. -16 then
                        Path := Path + 1;
                        Ok := Ok and then K = Material'Pos (Footpath) and then Height (if X = -17 then 1 else 0) = 8;
                     end if;
                  elsif Is_Half_Block (Q.W0) and then X = -6 and then Y = -20 then
                     Thin := Thin + 1;
                     Ok := Ok and then Z = Base and then Face = 4
                       and then (if K = Material'Pos (Fieldstone) then (Q.W0 and 16#300000#) = 16#300000#
                                 else K = Material'Pos (Dirt) and then (Q.W0 and 16#300000#) = 0);
                  elsif Is_Half_Block (Q.W0) and then X = -9 and then Y = -9 then
                     Pair := Pair + 1;
                     Ok := Ok and then Z = Base and then Face = 4
                       and then (if K = Material'Pos (Fieldstone) then (Q.W0 and 16#300000#) = 16#300000#
                                 else K = Material'Pos (Grass) and then (Q.W0 and 16#300000#) = 0);
                  end if;
               end;
            end loop;
            Castle.Mesher.Free (M);
         end loop;
      end loop;
      Check (Thin = 2, "a thin retaining wall meets its soil along a straight diagonal");
      Check (Ok and then Crossing = 1, "old turf fills a worked gap without raising a path through the bed");
      Check (Ok and then Shared = 4 and then Path = 2 and then Pair = 2,
             "a ridge across four stacks, a half-height path join and two halves of a flush stone edge");
      Castle.Edits.Clear;
      Rebuild (M, Gen);
      Check (Quads (M) = Quads (Clean) and then (for all Q of M.Solid.all => not Is_Grade (Q.W0)),
             "withdrawing the field leaves no ridges in the next world");
      Castle.Mesher.Free (M);
   end;

   --  2. Edits come back in a rebuilt stack: a dug block, one placed in
   --  the air, and a pocket dug 10 m down, well below the skin.
   declare
      G0  : constant Natural := Castle.Edits.Generation (CX, CY);
      M   : Castle.Mesher.Mesh;
      S   : Chunk_Stack_Access := new Chunk_Stack;
   begin
      Castle.Edits.Set (Bx, By, Zt, Air_Block);
      Castle.Edits.Set (Bx, By, Zt + 20, (Mat => Plank, State => 0));
      Castle.Edits.Set (Bx + 1, By, Zt - 40, Air_Block);
      Check (Castle.Edits.Generation (CX, CY) = G0 + 3, "each edit advances its stack's generation");
      Rebuild (M, Gen);
      Check (Gen = G0 + 3, "a rebuild reports the generation it reflects");
      Check (Work.G (10, 12, Zt).Mat = Air and then Work.G (10, 12, Zt + 20).Mat = Plank
             and then Work.G (11, 12, Zt - 40).Mat = Air, "a rebuilt stack carries its three edits");
      Check (Class_Of (Work.G (12, 12, Zt - 40).Mat) = Solid and then Work.G (12, 12, Zt - 40).Mat /= Deep
             and then Work.G (11, 12, Zt - 41).Mat /= Deep,
             "the deep pocket's walls and floor are real rock (" & Material'Image (Work.G (12, 12, Zt - 40).Mat)
             & ", " & Material'Image (Work.G (11, 12, Zt - 41).Mat) & "), not Deep");
      Check (Work.Air_From > Zt + 20, "a block placed in the air raises the stack's top");
      Check (Work.Skin (11 / 4, 12 / 4) <= (Zt - 40) / 4, "a dig 10 m down lowers the skin for that column");
      Pack (Work.all, S.all);
      Check (Block_In (S.all, 11, 12, Zt - 40).Mat = Air and then Block_In (S.all, 10, 12, Zt + 20).Mat = Plank,
             "the packed copy keeps the deep dig and the placed block");
      Free (S);
      Check (Quads (M) > Quads (Clean), "the mesh grows faces for them ("
             & Img (Quads (Clean)) & " -> " & Img (Quads (M)) & " quads)");
      Castle.Mesher.Free (M);
   end;

   --  3. An edit on the neighbour's edge reaches this stack's rim, and so
   --  does a whole brick there.
   declare
      G0  : constant Natural := Castle.Edits.Generation (CX, CY);
      Rim : Castle.Edits.Rim_Access;
      Mat : Material;
   begin
      Castle.Edits.Set ((CX + 1) * 32, By, Zt, Air_Block);         --  x = 0 of the stack east
      Check (Castle.Edits.Generation (CX, CY) = G0 + 1, "an edit on the neighbour's edge advances this stack too");
      Generate (W, CX, CY, Work.all);
      Castle.Edits.Apply (CX, CY, Work, Gen, Rim);
      Check (Rim /= null and then Castle.Edits.Rim_Material (Rim, 32, 12, Zt, Mat) and then Mat = Air,
             "and arrives in its rim at x = 32");
      Castle.Edits.Free (Rim);
      Castle.Edits.Set_Brick (CX * 32 - 4, By, Zt, Plank);          --  the stack west, at its east edge
      Generate (W, CX, CY, Work.all);
      Castle.Edits.Apply (CX, CY, Work, Gen, Rim);
      Check (Castle.Edits.Rim_Material (Rim, -1, 12, Zt, Mat) and then Mat = Plank
             and then not Castle.Edits.Rim_Material (Rim, -2, 12, Zt, Mat),
             "a neighbour's brick on the edge reaches the rim, and only its edge column");
      Castle.Edits.Free (Rim);
   end;

   --  4. A whole brick in one edit; a later block inside it wins.
   declare
      Rim : Castle.Edits.Rim_Access;
      B   : Block;
      N0  : constant Natural := Castle.Edits.Count;
      Bz  : constant Integer := (Zt / 4) * 4 - 4;          --  the brick under the top one
   begin
      Castle.Edits.Set_Brick (CX * 32 + 16, CY * 32 + 16, Bz, Air);
      Castle.Edits.Set (CX * 32 + 17, CY * 32 + 17, Bz + 1, (Mat => Shingle, State => 0));
      Check (Castle.Edits.Count = N0 + 2, "a brick is one edit, a block inside it another");
      Generate (W, CX, CY, Work.all);
      Castle.Edits.Apply (CX, CY, Work, Gen, Rim);
      Castle.Edits.Free (Rim);
      Check (Work.G (16, 16, Bz).Mat = Air and then Work.G (19, 19, Bz + 3).Mat = Air
             and then Work.G (17, 17, Bz + 1).Mat = Shingle, "the brick is dug out, the newer block inside it stays");
      Check (Castle.Edits.Find (CX * 32 + 18, CY * 32 + 18, Bz + 2, B) and then B.Mat = Air,
             "a lookup inside the brick finds the brick edit");
      Castle.Edits.Set_Brick (CX * 32 + 16, CY * 32 + 16, Bz, Dirt);
      Check (Castle.Edits.Count = N0 + 1, "a newer brick edit drops the older block edits inside it");
      Castle.Edits.Set_Brick (CX * 32 + 16, CY * 32 + 16, Bz, Air);
   end;

   --  5. Saves come back exactly, and damaged ones are refused.
   declare
      Dir    : constant String := Ada.Environment_Variables.Value ("TMPDIR", "/tmp");
      Path   : constant String := Dir & "/edit_check.castle";
      Before : Castle.Edits.Saved_Access := Castle.Edits.All_Edits;
      After  : Castle.Edits.Saved_Access;
      S      : Castle.Saves.Snapshot;
      Err    : Unbounded_String;
      Seed   : Castle.Hash.U64;
   begin
      S.Seed := 1;
      S.Clock := 1_234.5;
      S.Cam_X := 1_184.0;
      S.Cam_Dist := 70.0;
      Castle.Saves.Save (Path, S, Err);
      Check (Err = Null_Unbounded_String, "save writes " & Path & " ("
             & Img (Natural (Ada.Directories.Size (Path))) & " bytes for" & Before'Length'Image & " edits)");
      Check (not Ada.Directories.Exists (Path & ".tmp"), "the temporary file was renamed into place");
      Castle.Edits.Clear;
      Check (Castle.Edits.Count = 0, "edits cleared");
      Castle.Saves.Peek (Path, Seed, Err);
      Check (Err = Null_Unbounded_String and then Seed = 1, "peek reads the seed back");
      Castle.Saves.Load (Path, S, Err);
      After := Castle.Edits.All_Edits;
      Check (Err = Null_Unbounded_String and then S.Clock = 1_234.5 and then S.Cam_X = 1_184.0
             and then S.Cam_Dist = 70.0, "load restores the clock and camera");
      Check (After.all = Before.all, "load restores every edit exactly");
      Castle.Edits.Free (Before);
      Castle.Edits.Free (After);

      --  one flipped byte, then a cut-off file
      declare
         use Ada.Streams.Stream_IO;
         F    : Ada.Streams.Stream_IO.File_Type;
         N    : constant Stream_Element_Offset := Stream_Element_Offset (Ada.Directories.Size (Path));
         Data : Stream_Element_Array (1 .. N);
         Got  : Stream_Element_Offset;
      begin
         Open (F, In_File, Path);
         Read (F, Data, Got);
         Close (F);
         Data (N / 2) := Data (N / 2) xor 16#40#;
         Create (F, Out_File, Dir & "/edit_bad.castle");
         Write (F, Data);
         Close (F);
         Castle.Saves.Load (Dir & "/edit_bad.castle", S, Err);
         Check (Index (Err, "damaged") > 0, "a flipped byte is caught: " & To_String (Err));
         Data (N / 2) := Data (N / 2) xor 16#40#;
         Create (F, Out_File, Dir & "/edit_short.castle");
         Write (F, Data (1 .. N - 9));
         Close (F);
         Castle.Saves.Load (Dir & "/edit_short.castle", S, Err);
         Check (Err /= Null_Unbounded_String, "a cut-off file is refused: " & To_String (Err));
      end;
   end;

   --  A stack's ground summary kept small (John, 2026-11-14: "Sure build the
   --  compact summary"): nothing lost, read and written a column at a time.
   Put_Line ("a stack's ground summary kept small:");
   declare
      use Castle.Water;
      use type Interfaces.Integer_16;
      use type Interfaces.Integer_32;
      use type Interfaces.Unsigned_8;
      type Summary_Ptr is access Ground_Summary;
      Full : constant Summary_Ptr := new Ground_Summary;
      Back : constant Summary_Ptr := new Ground_Summary;
      Sky  : constant Interfaces.Integer_16 := Interfaces.Integer_16 (Castle.Dims.Height_B);   --  open to the sky
      Seed : Castle.Hash.U64 := 16#5EED#;
      function Next return Natural is
      begin
         Seed := Castle.Hash.Mix (Seed + 1);
         return Natural (Seed mod 1_000_000);
      end Next;
      --  a column of any kind: plain mostly, else none to four stretches, wet or dry, flowing or not
      function Any return Short_Column is
         C : Short_Column;
         R : constant Natural := Next mod 100;
         Z : Interfaces.Integer_16 := Sky;
      begin
         if R < 70 then
            C.N := 1;
            C.S (1) := (Floor => Interfaces.Integer_16 (Next mod 200), Ceil => Sky, Water => 0);
            return C;
         end if;
         C.N := Interfaces.Unsigned_8 (Next mod 5);
         C.Flowing := Next mod 3 = 0;
         C.Rest := (case Next mod 4 is
                       when 0 => 0, when 1 => Interfaces.Integer_32 (Next), when 2 => -Interfaces.Integer_32 (Next),
                       when others => Interfaces.Integer_32'Last - Interfaces.Integer_32 (Next mod 7));
         for I in 1 .. Natural (C.N) loop
            C.S (I).Ceil := Z;
            Z := Z - Interfaces.Integer_16 (1 + Next mod 40);
            C.S (I).Floor := Z;
            C.S (I).Water := Interfaces.Integer_16 (Next mod 3) * Interfaces.Integer_16 (Next mod 9);
            Z := Z - Interfaces.Integer_16 (1 + Next mod 20);
         end loop;
         return C;
      end Any;
      function Same_By_Column (S : Small_Summary; F : Ground_Summary) return Boolean is
        (for all X in F'Range (1) => (for all Y in F'Range (2) => Column_Of (S, X, Y) = F (X, Y)));
   begin
      --  real ground: the stack under the view, one of forest, one with the river in it
      declare
         type Place is record
            X, Y : Integer;
         end record;
         Places : constant array (1 .. 4) of Place := [(CX, CY), (148, 124), (150, 128), (172, 208)];
         All_Same, All_Small : Boolean := True;
         Most, Least : Natural := 0;
         Plain_N, Cols : Natural := 0;
      begin
         Least := Natural'Last;
         for P of Places loop
            Generate (W, P.X, P.Y, Work.all);
            Summarize (Work.all, Full.all);
            declare
               S : Small_Access := Shrink (Full.all);
            begin
               Expand (S.all, Back.all);
               All_Same := All_Same and then Back.all = Full.all and then Same_By_Column (S.all, Full.all);
               All_Small := All_Small and then Bytes_Of (S.all) < Ground_Summary'Size / 8 / 2;
               Most := Natural'Max (Most, Bytes_Of (S.all));
               Least := Natural'Min (Least, Bytes_Of (S.all));
               for X in Full'Range (1) loop
                  for Y in Full'Range (2) loop
                     Cols := Cols + 1;
                     if Is_Plain (Full (X, Y)) then
                        Plain_N := Plain_N + 1;
                     end if;
                  end loop;
               end loop;
               Free (S);
            end;
         end loop;
         Check (All_Same,
                "four stacks of the world (open land, forest, the river, a mountain forest): each summary kept small"
                & " unpacks to the very summary, and reads the same column by column");
         Check (All_Small and then Plain_N * 10 > Cols * 7,
                "and takes" & Least'Image & " to" & Most'Image & " bytes where it took"
                & Natural'Image (Ground_Summary'Size / 8) & " (" & Img (100.0 * Float (Plain_N) / Float (Cols), 0)
                & " % of their columns plain: one stretch, open to the sky, dry)");
      end;
      --  made-up columns of every kind
      declare
         S : Small_Access;
         By_N : array (0 .. 4) of Natural := [others => 0];
         Plain_N, Neg_Rest, Big_Rest, Flowing_N : Natural := 0;
      begin
         for X in Full'Range (1) loop
            for Y in Full'Range (2) loop
               Full (X, Y) := Any;
               By_N (Natural (Full (X, Y).N)) := By_N (Natural (Full (X, Y).N)) + 1;
               Plain_N := Plain_N + (if Is_Plain (Full (X, Y)) then 1 else 0);
               Neg_Rest := Neg_Rest + (if Full (X, Y).Rest < 0 then 1 else 0);
               Big_Rest := Big_Rest + (if Full (X, Y).Rest > 16#7FFF_0000# then 1 else 0);
               Flowing_N := Flowing_N + (if Full (X, Y).Flowing then 1 else 0);
            end loop;
         end loop;
         Full (0, 0) := (N => 1, Flowing => False, Rest => 0, S => [1 => (0, Sky, 0), others => (0, 0, 0)]);  --  floor 0
         Full (0, 1) := (N => 1, Flowing => False, Rest => 5, S => [1 => (40, Sky, 0), others => (0, 0, 0)]); --  a rest alone
         Full (0, 2) := (N => 1, Flowing => True, Rest => 0, S => [1 => (40, Sky, 0), others => (0, 0, 0)]);  --  flowing alone
         Full (0, 3) := (N => 1, Flowing => False, Rest => 0, S => [1 => (40, Sky, 3), others => (0, 0, 0)]); --  water alone
         Full (0, 4) := (N => 1, Flowing => False, Rest => 0, S => [1 => (40, 90, 0), others => (0, 0, 0)]);  --  a roof alone
         S := Shrink (Full.all);
         Expand (S.all, Back.all);
         Check (Back.all = Full.all and then Same_By_Column (S.all, Full.all)
                and then (for all N of By_N => N > 0) and then Plain_N > 500 and then Neg_Rest > 10 and then Big_Rest > 10
                and then Flowing_N > 10
                and then not Is_Plain (Full (0, 1)) and then not Is_Plain (Full (0, 2)) and then not Is_Plain (Full (0, 3))
                and then not Is_Plain (Full (0, 4)) and then Is_Plain (Full (0, 0)),
                "a made-up summary with columns of every kind (none to four stretches, water, source water, rest levels"
                & " of every sign and size, a roof over one stretch): the same back, in" & Bytes_Of (S.all)'Image & " bytes");
         --  written a column at a time, against the whole summary written the same
         declare
            In_Plain, In_Words, Again_N, Wrong : Natural := 0;
            Tight : Boolean := True;
         begin
            for K in 1 .. 4_000 loop
               declare
                  X : constant Integer := Next mod 32;
                  Y : constant Integer := Next mod 32;
                  --  (often a column like the one that is there: the cases that are written in place)
                  Was : constant Short_Column := Full (X, Y);
                  C : Short_Column := Any;
                  Again : Boolean;
               begin
                  if Next mod 3 = 0 and then not Is_Plain (Was) and then Was.N > 0 then
                     C := Was;
                     C.S (1).Water := C.S (1).Water + 1;
                     C.Flowing := not C.Flowing;
                     C.Rest := C.Rest / 2 - 3;
                  end if;
                  Full (X, Y) := C;
                  Set_Column (S, X, Y, C, Again);
                  if Again then
                     Again_N := Again_N + 1;
                  elsif Is_Plain (C) then
                     In_Plain := In_Plain + 1;
                  else
                     In_Words := In_Words + 1;
                  end if;
                  if K mod 16 = 0 or else K > 3_900 then
                     Expand (S.all, Back.all);
                     if Back.all /= Full.all then
                        Wrong := Wrong + 1;
                     end if;
                     declare
                        T : Small_Access := Shrink (Full.all);
                     begin
                        Tight := Tight and then Bytes_Of (T.all) = Bytes_Of (S.all);
                        Free (T);
                     end;
                  end if;
               end;
            end loop;
            Check (Wrong = 0 and then In_Plain > 300 and then In_Words > 300 and then Again_N > 300,
                   "four thousand columns written one at a time:" & In_Plain'Image & " plain over plain," & In_Words'Image
                   & " over their own words," & Again_N'Image & " by packing the summary again; it is the whole summary"
                   & " written the same, every time looked");
            Check (Tight, "and it never takes a byte more than that summary packed afresh");
         end;
         Free (S);
      end;
      --  through the kept blocks: small and whole answer the same, before an edit and after
      declare
         type Cols is array (0 .. 31, 0 .. 31) of Column;
         type Cols_Ptr is access Cols;
         A, B : constant Cols_Ptr := new Cols;
         SX : constant := 150;
         SY : constant := 128;
         Known_All : Boolean := True;
         procedure Keep_And_Read (Small : Boolean; Into : Cols_Ptr; Repacks : out Natural) is
            Packed : Chunk_Stack_Access := new Chunk_Stack;
            Sum    : Summary_Access := new Ground_Summary;
            Gen    : Natural;
            Rim    : Castle.Edits.Rim_Access;
            Known  : Boolean;
            R0     : constant Natural := Castle.World_Blocks.Summary_Repacks;
         begin
            Castle.Edits.Clear;
            Castle.World_Blocks.Small_Summaries := Small;
            Generate (W, SX, SY, Work.all);
            Castle.Edits.Apply (SX, SY, Work, Gen, Rim);
            Castle.Edits.Free (Rim);
            Summarize (Work.all, Sum.all);
            Pack (Work.all, Packed.all);
            Castle.World_Blocks.Keep (SX, SY, Packed, Gen, Sum);
            --  a pit dug four blocks deep into dry ground, a column walled up to the sky's foot, a
            --  block put into the river: each told to the kept blocks as the game tells them
            for Bx in SX * 32 + 3 .. SX * 32 + 6 loop
               for By in SY * 32 + 3 .. SY * 32 + 6 loop
                  declare
                     C : Column;
                  begin
                     Castle.World_Blocks.Ground (Bx, By, C, Known);
                     for Z in C.S (1).Floor - 4 .. C.S (1).Floor - 1 loop
                        Castle.Edits.Set (Bx, By, Z, Air_Block);
                        Castle.World_Blocks.Note_Edit (Bx, By);
                        Castle.World_Blocks.Reground (Bx, By, Z, Z);
                     end loop;
                     if Bx = SX * 32 + 6 then
                        for Z in C.S (1).Floor + 6 .. C.S (1).Floor + 8 loop      --  a lintel over it: two stretches
                           Castle.Edits.Set (Bx, By, Z, (Mat => Plank, State => 0));
                           Castle.World_Blocks.Note_Edit (Bx, By);
                           Castle.World_Blocks.Reground (Bx, By, Z, Z);
                        end loop;
                     end if;
                  end;
               end loop;
            end loop;
            for X in 0 .. 31 loop
               for Y in 0 .. 31 loop
                  Castle.World_Blocks.Ground (SX * 32 + X, SY * 32 + Y, Into (X, Y), Known);
                  Known_All := Known_All and then Known;
               end loop;
            end loop;
            Repacks := Castle.World_Blocks.Summary_Repacks - R0;
            Castle.World_Blocks.Drop (SX, SY);
         end Keep_And_Read;
         RA, RB : Natural;
         Two : Natural := 0;
      begin
         Keep_And_Read (True, A, RA);
         Keep_And_Read (False, B, RB);
         Castle.World_Blocks.Small_Summaries := True;
         Castle.Edits.Clear;
         for X in 0 .. 31 loop
            for Y in 0 .. 31 loop
               Two := Two + (if A (X, Y).N >= 2 then 1 else 0);
            end loop;
         end loop;
         Check (Known_All and then A.all = B.all and then RA > 0 and then RB = 0 and then Two >= 4,
                "a stack kept by the game's own calls, a pit dug in it and a lintel laid over one side: every column"
                & " answers the same with its summary small and whole (" & RA'Image & " packings again;" & Two'Image
                & " columns of two stretches or more)");
      end;
   end;

   --  A chunk's fine bricks kept small (2026-11-14): a brick of up to sixteen
   --  different blocks is those blocks and, for each place, which; of more,
   --  whole.  Nothing lost, whatever a brick holds.
   Put_Line ("fine bricks kept small:");
   declare
      Mats : constant array (0 .. 9) of Material :=
        [Air, Dirt, Grass, Granite, Leaves, Log, Tall_Grass, Castle.Blocks.Water, Thatch, Boulder];
      --  the brick at the top of what the stack holds, at brick column (I, J): filled with N different blocks
      function Top_M return Integer is ((Work.Air_From - 1) / 4);
      procedure Fill_Brick (I, J : Integer; N : Positive) is
         P : Natural := 0;
      begin
         for X in 0 .. 3 loop
            for Y in 0 .. 3 loop
               for Z in 0 .. 3 loop
                  --  (the first N places each another block, the rest going round them: a state
                  --  where the materials run out, so a block is its material and its state)
                  Work.G (4 * I + X, 4 * J + Y, 4 * Top_M + Z) :=
                    (Mat => Mats ((P mod N) mod 10), State => Interfaces.Unsigned_8 ((P mod N) / 10));
                  P := P + 1;
               end loop;
            end loop;
         end loop;
      end Fill_Brick;
      Kinds : constant array (0 .. 7) of Positive := [2, 3, 4, 5, 15, 16, 17, 64];
      function All_Back (S : Chunk_Stack) return Natural is
         Bad : Natural := 0;
      begin
         for X in 0 .. 31 loop
            for Y in 0 .. 31 loop
               for Z in Work.Skin (X / 4, Y / 4) * 4 .. Work.Air_From + 8 loop
                  if Block_In (S, X, Y, Z) /= Work.G (X, Y, Z) then
                     Bad := Bad + 1;
                  end if;
               end loop;
            end loop;
         end loop;
         return Bad;
      end All_Back;
      Small, Whole : Chunk_Stack_Access := new Chunk_Stack;
      Bad_S, Bad_W : Natural;
      ZS, ZW : Stack_Sizes;
      Whole_Back : Boolean := True;
   begin
      Castle.Edits.Clear;
      Generate (W, 148, 124, Work.all);                  --  forest: trees, plants, the ground under them
      for N in Kinds'Range loop
         Fill_Brick (N, 0, Kinds (N));
      end loop;
      Castle.Chunks.Small_Bricks := True;
      Pack (Work.all, Small.all);
      Castle.Chunks.Small_Bricks := False;
      Pack (Work.all, Whole.all);
      Castle.Chunks.Small_Bricks := True;
      Bad_S := All_Back (Small.all);
      Bad_W := All_Back (Whole.all);
      ZS := Sizes_Of (Small.all);
      ZW := Sizes_Of (Whole.all);
      for N in Kinds'Range loop
         declare
            C : Chunk renames Small (4 * Top_M / 32);
            F : constant Fine_Brick := Fine_At (C, N, 0, Top_M mod 8);
         begin
            for X in 0 .. 3 loop
               for Y in 0 .. 3 loop
                  for Z in 0 .. 3 loop
                     Whole_Back := Whole_Back and then F (X, Y, Z) = Work.G (4 * N + X, 4 * 0 + Y, 4 * Top_M + Z);
                  end loop;
               end loop;
            end loop;
         end;
      end loop;
      Check (Bad_S = 0 and then Bad_W = 0 and then Whole_Back,
             "a stack of forest with bricks made up of 2, 3, 4, 5, 15, 16, 17 and 64 different blocks: every block"
             & " reads back, kept small and written whole");
      Check (ZS.Fine = ZW.Fine and then ZS.Bytes_Fine * 4 < ZW.Bytes_Fine and then ZS.Bytes_Grids = ZW.Bytes_Grids,
             "its fine bricks take" & ZS.Bytes_Fine'Image & " bytes kept small where they take" & ZW.Bytes_Fine'Image
             & " whole, and are the same bricks by what they hold");
      Free (Small);
      Free (Whole);
   end;

   ------------------------------------------------------------------ the far view
   --  The world at coarser blocks (Castle.Lod): how eight cells become one, how a tile's cells are meshed,
   --  and that a tile is the world as it is, edits and all.
   Put_Line ("the far view:");
   declare
      use Castle.Lod;
      use type Interfaces.Unsigned_32;
      S : constant Scratch_Access := new Scratch;

      function Count (Q : Castle.Mesher.Quad_Access) return Natural is (if Q = null then 0 else Q'Length);

      --  Upload_Far counts each group and Draw skips that many quads
      --  together. A diagonal wall in the +X run would vanish from the west.
      function Ordered (M : Castle.Mesher.Mesh) return Boolean is
         Last : Draw_Group := Draw_Group'First;
      begin
         for Q of M.Solid.all loop
            if Group_Of (Q) < Last or else (Castle.Mesher.Is_Half_Block (Q.W0) and then Group_Of (Q) /= Bank_Group) then
               return False;
            end if;
            Last := Group_Of (Q);
         end loop;
         return True;
      end Ordered;

      --  A mesh's quads, hashed in their order; Ok: every one of them lies inside its tile.
      function Hash_Of (M : Castle.Mesher.Mesh; Ok : out Boolean) return Interfaces.Unsigned_64 is
         H : Interfaces.Unsigned_64 := 14695981039346656037;
         procedure Take (Q : Castle.Mesher.Quad) is
            X  : constant Integer := Integer (Q.W0 and 31);
            Y  : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 5) and 31);
            Z  : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 10) and 1023);
            Wd : constant Integer :=
              (if Castle.Mesher.Is_Half_Block (Q.W0) then 1 else Integer (Interfaces.Shift_Right (Q.W0, 20) and 31) + 1);
            Fc : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 25) and 7);
            Ht : constant Integer := Integer (Q.W1 and 255) + 1;
         begin
            H := (H xor Interfaces.Unsigned_64 (Q.W0)) * 1099511628211;
            H := (H xor Interfaces.Unsigned_64 (Q.W1)) * 1099511628211;
            if Fc > 5 or else Z not in M.Z_Lo .. M.Z_Hi
              or else (if Fc < 2 then Y + Wd > 32 or else Z + Ht > M.Z_Hi + 1
                       elsif Fc < 4 then X + Wd > 32 or else Z + Ht > M.Z_Hi + 1
                       else X + Wd > 32 or else Y + Ht > 32)
            then
               Ok := False;
            end if;
         end Take;
      begin
         Ok := True;
         if M.Solid /= null then
            for Q of M.Solid.all loop
               Take (Q);
            end loop;
         end if;
         if M.Water /= null then
            for Q of M.Water.all loop
               Take (Q);
            end loop;
         end if;
         return H;
      end Hash_Of;

      Flat  : constant Edge_Tops := [others => 3];
      M     : Castle.Mesher.Mesh;
      Ok    : Boolean;
      Ed    : Boolean;
   begin
      --  eight cells to one
      Check (Parent ([Leaves, Pine_Needles, Leaves, others => Air]) = Leaves
             and then Parent ([Pine_Needles, Pine_Needles, Pine_Needles, others => Air]) = Pine_Needles
             and then Parent ([Leaves, Leaves, Grass, others => Air]) = Air
             and then Parent ([Leaves, Leaves, Plank, others => Air]) = Air
             and then Parent ([Leaves, Leaves, Leaves, Water, others => Air]) = Water,
             "three leaves survive a reduction only in a cluster of leaves and air");
      Castle.Mesher.Full_Trees := False;
      Check (Parent ([Leaves, Leaves, Leaves, others => Air]) = Air,
             "the original crown needs four leaves");
      Castle.Mesher.Full_Trees := True;
      Check (Ring_Radius (160.0, 0) = 160.0 and then Ring_Radius (160.0, 1) = 320.0
             and then Ring_Radius (160.0, 3) = 1_280.0, "the standard tile transitions stay in place");
      Long_Lod := True;
      Check (Ring_Radius (160.0, 0) = 160.0 and then Ring_Radius (160.0, 1) = 400.0
             and then Ring_Radius (160.0, 2) = 800.0 and then Ring_Radius (160.0, 3) = 1_600.0,
             "long LOD moves only the transitions between distant tiles");
      --  On a return pan there are extra stacks in memory. Even with
      --  the focus in the nearest corner, none may shade the snow.
      declare
         Covered : Boolean := True;
      begin
         for View in 16 .. 320 loop
            declare
               R : constant Integer := Stack_Radius (Float (View));
               Reach : constant Float := Shelter_Radius (Float (View)) + 0.5;
            begin
               for X in 0 .. R + 1 loop
                  for Y in 0 .. R + 1 loop
                     if X ** 2 + Y ** 2 > R ** 2 then
                        Covered := Covered and then
                          Float (Integer'Max (0, X - 1) ** 2 + Integer'Max (0, Y - 1) ** 2)
                          * Stack_M ** 2 >= Reach ** 2;
                     end if;
                  end loop;
               end loop;
            end;
         end loop;
         Check (Covered and then Shelter_Radius (160.0) = 148.0
                and then Shelter_Radius (48.0) = 36.0 and then Shelter_Radius (8.0) = 0.0,
                "rain and snow shelter stays inside the stacks requested from either direction");
      end;
      Long_Lod := False;
      Check (Parent ([others => Air]) = Air
             and then Parent ([Dirt, Dirt, Dirt, Dirt, Air, Air, Air, Air]) = Dirt
             and then Parent ([Dirt, Dirt, Dirt, Dirt, Grass, Grass, Air, Air]) = Grass
             and then Parent ([Dirt, Dirt, Dirt, Air, Air, Air, Air, Air]) = Air
             and then Parent ([Sand, Sand, Sand, Sand, Water, Water, Air, Air]) = Water
             and then Parent ([Water, Water, Water, Water, Air, Air, Air, Air]) = Water
             and then Parent ([Water, Air, Air, Air, Air, Air, Air, Air]) = Air
             and then Parent ([Log, Air, Air, Air, Log, Air, Air, Air]) = Log
             and then Parent ([Leaves, Air, Air, Air, Leaves, Air, Air, Air]) = Air
             and then Parent ([Leaves, Leaves, Log, Air, Leaves, Leaves, Air, Air]) = Leaves
             and then Parent ([Daub, Daub, Air, Air, Thatch, Thatch, Air, Air]) = Thatch,
             "eight cells become one: half full is something, and what is on top names it; water on top stays"
             & " water; two of a thing thin by nature (a trunk, a wall) keep it; two of leaves do not");

      --  a made-up tile: ground three cells deep, level with what is beside it
      for X in 0 .. 31 loop
         for Y in 0 .. 31 loop
            for Z in 0 .. 7 loop
               S.C (X, Y, Z) := (if Z < 3 then Dirt else Air);
            end loop;
         end loop;
      end loop;
      Mesh_Cells (S.all, 0, 7, Flat, Flat, Flat, Flat, M);
      Check (Count (M.Solid) = 5 and then Count (M.Water) = 0 and then Hash_Of (M, Ok) /= 0 and then Ok,
             "level ground is one quad, and its four edges a skirt each (" & Img (Count (M.Solid)) & " quads)");
      Castle.Mesher.Free (M);
      S.C (14, 15, 3) := Grass;
      S.C (15, 14, 3) := Grass;
      S.C (15, 15, 3) := Grass;
      Mesh_Cells (S.all, 0, 7, Flat, Flat, Flat, Flat, M);
      Check ((for some Q of M.Solid.all => Castle.Mesher.Is_Half_Block (Q.W0))
             and then Hash_Of (M, Ok) /= 0 and then Ok,
             "the distant hillside uses the same diagonal within the tile");
      Check (Ordered (M), "diagonal faces have their own run after the six directions of a distant tile");
      Castle.Mesher.Free (M);
      S.C (14, 15, 3) := Air;
      S.C (15, 14, 3) := Air;
      S.C (15, 15, 3) := Air;
      --  a pillar on it, a pond in it, and lower ground beside it to the west
      S.C (10, 10, 3) := Log;
      S.C (10, 10, 4) := Log;
      S.C (20, 20, 2) := Water;
      S.C (21, 20, 2) := Water;
      declare
         Low : constant Edge_Tops := [others => 1];
         Pillar, West_Wall : Natural := 0;
      begin
         Mesh_Cells (S.all, 0, 7, Low, Flat, Flat, Flat, M);
         for Q of M.Solid.all loop
            declare
               X  : constant Integer := Integer (Q.W0 and 31);
               Y  : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 5) and 31);
               Z  : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 10) and 1023);
               Fc : constant Integer := Integer (Interfaces.Shift_Right (Q.W0, 25) and 7);
               Mt : constant Integer := Integer (Interfaces.Shift_Right (Q.W1, 8) and 127);
            begin
               if Mt = Material'Pos (Log) and then X = 10 and then Y = 10 and then Z in 3 .. 4 then
                  Pillar := Pillar + 1;
               end if;
               if Fc = 1 and then X = 0 and then Z = 1 then      --  the west face, from where the ground beside it ends
                  West_Wall := West_Wall + 1;
               end if;
            end;
         end loop;
         Check (Pillar in 5 .. 9 and then Count (M.Water) = 1 and then West_Wall >= 1 and then Hash_Of (M, Ok) /= 0
                and then Ok,
                "a pillar two cells high is its four sides and its top (" & Img (Pillar) & " quads: a side is two where"
                & " its foot is shaded); two cells of water are one quad of water (" & Img (Count (M.Water))
                & "); lower ground beside the tile shows the tile's side down to it (" & Img (West_Wall) & ")");
         Castle.Mesher.Free (M);
      end;

      --  Natural oak beside construction timber must stay in its own place.
      S.C (11, 10, 3) := Log;
      S.C (11, 10, 4) := Log;
      S.Has_Frame := True;
      S.Framed (11, 10, 3) := True;
      S.Framed (11, 10, 4) := True;
      Mesh_Cells (S.all, 0, 7, Flat, Flat, Flat, Flat, M);
      Check ((for some Q of M.Solid.all => (Q.W1 and Castle.Mesher.Frame_Bit) /= 0)
             and then (for all Q of M.Solid.all =>
                         ((Q.W1 and Castle.Mesher.Frame_Bit) /= 0) =
                           ((Q.W0 and 31) = 11 and then (Interfaces.Shift_Right (Q.W1, 8) and 127) = Material'Pos (Log))),
             "a distant tree and a frame post stay separate even where the oak faces meet");
      Castle.Mesher.Free (M);

      --  Reuse a worker that had a mountain in it for strips of a
      --  much lower forest. A later whole stack must clear the peak.
      declare
         Forest : Stack_Work_Access := new Stack_Work;
         Matches : Boolean := True;
         procedure Compare (Region : Stack_Region) is
         begin
            Generate (W, 142, 128, Work.all, Region => Region);
            for X in Region.X_Lo .. Region.X_Hi loop
               for Y in Region.Y_Lo .. Region.Y_Hi loop
                  for Z in 0 .. Castle.Dims.Height_B - 1 loop
                     Matches := Matches and then Forest.G (X, Y, Z) = Work.G (X, Y, Z);
                  end loop;
               end loop;
            end loop;
         end Compare;
      begin
         Generate (W, 142, 128, Forest.all);
         Generate (W, 160, 154, Work.all);
         Matches := Work.Air_From > Forest.Air_From;
         for L in Level loop
            Compare ((0, Cell_B (L) - 1, 0, 31));
            Compare ((0, 31, 32 - Cell_B (L), 31));
            Compare ((32 - Cell_B (L), 31, 0, Cell_B (L) - 1));
         end loop;
         Compare (Whole_Stack);
         Check (Matches and then Work.Air_From = Forest.Air_From,
                "every rim width and the next full stack match generation from clean scratch");
         Free (Forest);
      end;

      --  A real worker must hand back the original blocks even where
      --  the mesh uses a different tree. Compare both against fresh
      --  stacks before testing the first cut on an isolated crown.
      declare
         use type Castle.Streaming.Result_Access;
         Tx : constant := 142;
         Ty : constant := 128;
         R : Castle.Streaming.Result_Access;
         Stored : Boolean := True;
         Different : Boolean := False;
         Expected : Interfaces.Unsigned_64;
         Valid : Boolean;
      begin
         Castle.Edits.Clear;
         Castle.Streaming.Start (W, 1);
         Castle.Streaming.Wanted (Tx, Ty) := True;
         Castle.Streaming.Request (Tx, Ty, 0.0);
         for Attempt in 1 .. 10_000 loop
            Castle.Streaming.Poll (R);
            exit when R /= null;
            delay 0.001;
         end loop;
         Castle.Streaming.Stop;
         if R /= null then
            Generate (W, Tx, Ty, Work.all);
            for X in Local_Block loop
               for Y in Local_Block loop
                  for Z in Work.Skin (X / 4, Y / 4) * 4 .. Work.Air_From - 1 loop
                     Stored := Stored and then Block_In (R.Packed.all, X, Y, Z) = Work.G (X, Y, Z);
                  end loop;
               end loop;
            end loop;
            Generate (W, Tx, Ty, Work.all, Grow => Castle.Mesher.Grow_Tree'Access);
            for X in Local_Block loop
               for Y in Local_Block loop
                  for Z in Work.Skin (X / 4, Y / 4) * 4 .. Work.Air_From - 1 loop
                     Different := Different or else Block_In (R.Packed.all, X, Y, Z) /= Work.G (X, Y, Z);
                  end loop;
               end loop;
            end loop;
            Castle.Mesher.Build (W, Tx, Ty, Work.all, M);
            Expected := Hash_Of (M, Valid);
            Check (Stored and then Different and then Hash_Of (R.M, Ok) = Expected,
                   "a worker draws the larger trees and packs the original forest for play");
            Castle.Mesher.Free (M);
            Castle.Streaming.Free (R);
         else
            Check (False, "a forest stack returned from the worker");
         end if;
      end;

      --  The broadleaf at 1197,1063 reaches over a stack boundary.
      --  Cut exactly the blocks in the original shape, as a forester
      --  does. A second stack must see the cut at the trunk as well.
      declare
         use Castle.Flora;
         T : constant Tree := Tree_At (W, 299, 265);
         Tx : constant Integer := T.Bx / 32;
         Ty : constant Integer := T.By / 32;
         Across, Higher, Left : Natural := 0;
         function Clear_Others (X, Y : Integer) return Boolean is (X /= T.Bx or else Y /= T.By);
         procedure Cut (X, Y, Z : Integer; Kind : Material) is
            pragma Unreferenced (Kind);
         begin
            if Z > T.Bz then
               Castle.Edits.Set (X, Y, Z, Air_Block);
            end if;
         end Cut;
      begin
         for Standing in reverse Boolean loop
            if not Standing then
               Tree_Blocks (T, Cut'Access);
            end if;
            for I in Tx - 1 .. Tx + 1 loop
               for J in Ty - 1 .. Ty + 1 loop
                  declare
                     Rim : Castle.Edits.Rim_Access;
                  begin
                     Generate (W, I, J, Work.all, Clear_Others'Access, Grow => Castle.Mesher.Grow_Tree'Access);
                     Castle.Edits.Apply (I, J, Work, Gen, Rim);
                     Castle.Edits.Free (Rim);
                  end;
                  for X in Local_Block loop
                     for Y in Local_Block loop
                        for Z in T.Bz + 1 .. Work.Air_From - 1 loop
                           if Work.G (X, Y, Z).Mat in Trunk | Crown then
                              if not Standing then
                                 Left := Left + 1;
                              elsif I /= Tx or else J /= Ty then
                                 Across := Across + 1;
                              elsif I * 32 + X = T.Bx and then J * 32 + Y = T.By
                                and then Z > T.Bz + T.Trunk_H and then Work.G (X, Y, Z).Mat = T.Bark
                              then
                                 Higher := Higher + 1;
                              end if;
                           end if;
                        end loop;
                     end loop;
                  end loop;
               end loop;
            end loop;
         end loop;
         Check (T.Valid and then Across > 0 and then Higher > 0 and then Left = 0,
                "a taller tree crossing a stack edge leaves no floating crown after the original cut"
                & " (across" & Across'Image & ", higher" & Higher'Image & ", left" & Left'Image & ")");
         Castle.Edits.Clear;
      end;

      --  Bare rock at the foot of the mountain. Only count walls
      --  with at least one arm beyond their own stack or tile.
      Castle.Edits.Clear;
      for L in 0 .. Max_Level loop
         declare
            use Interfaces;
            Side : constant Positive := 8 * 2 ** L;
            TX   : constant Natural := 1_220 / Side;
            TY   : constant Natural := 1_130 / Side;
            Across : Natural := 0;
         begin
            if L = 0 then
               Rebuild (M, Gen, TX, TY);
            else
               Build_Tile (W, L, TX, TY, Work, S.all, M, Ed);
            end if;
            for Q of M.Solid.all loop
               if Castle.Mesher.Is_Half_Block (Q.W0) and then (Shift_Right (Q.W0, 25) and 7) = 0
                 and then Material'Val (Shift_Right (Q.W1, 8) and 127) in Granite .. Sandstone
                 and then ((Q.W0 and 31) = 31 * (Shift_Right (Q.W0, 20) and 1)
                           or else (Shift_Right (Q.W0, 5) and 31) = 31 * (Shift_Right (Q.W0, 21) and 1))
               then
                  Across := Across + 1;
               end if;
            end loop;
            Check (Across > 0 and then (L = 0 or else Ordered (M)),
                   "level" & L'Image & " joins rock across a terrain seam (" & Img (Across) & " walls)");
            Castle.Mesher.Free (M);
         end;
      end loop;

      --  At level two a brick is a cell. All three stones are in
      --  other tiles, one row above this tile's highest solid block.
      declare
         use Castle.Mesher;
         T : constant Integer := Tiles (2) / 2;
         B : constant Integer := (T + 1) * Castle.Dims.Chunk_B * Cell_B (2);
         Z : constant := 100;
         function Has (Face : Natural) return Boolean is
           (for some Q of M.Solid.all => Q = Half_Face (31, 31, Face, Z, 3, Fieldstone));
      begin
         Castle.Edits.Set_Brick (B - 4, B - 4, (Z - 1) * 4, Dirt);
         Castle.Edits.Set_Brick (B, B - 4, Z * 4, Fieldstone);
         Castle.Edits.Set_Brick (B - 4, B, Z * 4, Fieldstone);
         Castle.Edits.Set_Brick (B, B, Z * 4, Fieldstone);
         Build_Tile (W, 2, T, T, Work, S.all, M, Ed);
         Check (M.Z_Hi = Z and then Has (0) and then Has (4) and then Ordered (M),
                "a four-tile corner gets a diagonal and a cap inside its new height bounds");
         Free (M);
         Half_Blocks := False;
         Build_Tile (W, 2, T, T, Work, S.all, M, Ed);
         Check ((for all Q of M.Solid.all => not Is_Half_Block (Q.W0)),
                "the square-edged comparison also disables distant half blocks");
         Free (M);
         Half_Blocks := True;
         Castle.Edits.Set_Brick (B, B, Z * 4, Air);
         Build_Tile (W, 2, T, T, Work, S.all, M, Ed);
         Check (not Has (0) and then not Has (4), "removing just the diagonal backing reopens the distant corner");
         Free (M);
      end;

      --  tiles of the world: the same twice, every quad inside its tile; and an edit shows
      declare
         H1, H2 : Interfaces.Unsigned_64;
         All_Ok : Boolean := True;
         Same   : Boolean := True;
         Quads  : Natural := 0;
      begin
         Castle.Edits.Clear;                     --  (the world as it was made, from here on)
         for L in Level loop
            Build_Tile (W, L, Tiles (L) / 2 + 1, Tiles (L) / 2, Work, S.all, M, Ed);
            H1 := Hash_Of (M, Ok);
            All_Ok := All_Ok and then Ok and then Count (M.Solid) > 100 and then Ordered (M);
            Quads := Quads + Count (M.Solid) + Count (M.Water);
            Castle.Mesher.Free (M);
            Build_Tile (W, L, Tiles (L) / 2 + 1, Tiles (L) / 2, Work, S.all, M, Ed);
            H2 := Hash_Of (M, Ok);
            Same := Same and then H1 = H2;
            Castle.Mesher.Free (M);
         end loop;
         Check (All_Ok and then Same,
                "a tile of the world at each of the four levels: the same made twice, every quad inside its tile ("
                & Img (Quads) & " quads the four)" & (if All_Ok then "" else " [bounds, count or draw order]")
                & (if Same then "" else " [not the same twice]"));
      end;
      declare
         --  a pit 8 m square and 4 m deep, inside a tile of level 2 (and of the tiles over it)
         TX : constant Integer := Tiles (2) / 2 + 3;
         TY : constant Integer := Tiles (2) / 2 - 2;
         Bx : constant Integer := TX * 128 + 64;
         By : constant Integer := TY * 128 + 64;
         Before, Dug, After : array (Level) of Interfaces.Unsigned_64;
         Flagged : Boolean := True;
      begin
         Castle.Edits.Clear;
         for L in Level loop
            Build_Tile (W, L, Bx / (32 * 2 ** L), By / (32 * 2 ** L), Work, S.all, M, Ed);
            Before (L) := Hash_Of (M, Ok);
            Castle.Mesher.Free (M);
         end loop;
         for X in Bx .. Bx + 31 loop
            for Y in By .. By + 31 loop
               for Z in Castle.Geology.Surface_B (W, X, Y) - 16 .. Castle.Geology.Surface_B (W, X, Y) + 3 loop
                  Castle.Edits.Set (X, Y, Z, Air_Block);
               end loop;
            end loop;
         end loop;
         for L in Level loop
            Build_Tile (W, L, Bx / (32 * 2 ** L), By / (32 * 2 ** L), Work, S.all, M, Ed);
            Dug (L) := Hash_Of (M, Ok);
            Flagged := Flagged and then Ed;
            Castle.Mesher.Free (M);
         end loop;
         Castle.Edits.Clear;
         for L in Level loop
            Build_Tile (W, L, Bx / (32 * 2 ** L), By / (32 * 2 ** L), Work, S.all, M, Ed);
            After (L) := Hash_Of (M, Ok);
            Castle.Mesher.Free (M);
         end loop;
         Check (Flagged and then (for all L in Level => Dug (L) /= Before (L) and then After (L) = Before (L)),
                "a pit 8 m square dug in the world is in its tile at every level, and the tile says it holds an edit;"
                & " the edits gone, each tile is as it was"
                & (if Flagged then "" else " [not flagged]")
                & (if (for all L in Level => Dug (L) /= Before (L)) then "" else " [a level is unchanged by the pit]")
                & (if (for all L in Level => After (L) = Before (L)) then "" else " [a level did not come back]"));
      end;
   end;

   ------------------------------------------------------------------ the far land
   --  The whole world as one coarse sheet (Castle.Far), from the generator's map alone.
   Put_Line ("the far land:");
   declare
      use Castle.Far;
      Set     : Castle.Textures.Texture_Set := Castle.Textures.Generate (W.Seed);
      Z       : constant Height_Grid_Access := new Height_Grid;
      C       : constant Texel_Grid_Access := new Texel_Grid;
      T0      : constant Ada.Calendar.Time := Ada.Calendar.Clock;
      Seconds : Float;
      By_Class : array (Class) of Natural := [others => 0];
      Over, Looked : Natural := 0;
      Deepest : Float := 0.0;                 --  how far under the land the sheet goes at most, where looked at
      Trees, Crowns, Wet_N, Wet_Cells : Natural := 0;
   begin
      Build (W, Set.Overall.all, Z.all, C.all);
      Seconds := Float (Ada.Calendar."-" (Ada.Calendar.Clock, T0));
      --  never above the land as it was made: every seventh corner against the four block columns round it
      for J in 1 .. Cells - 1 loop
         for I in 1 .. Cells - 1 loop
            if (I + 3 * J) mod 7 = 0 then
               Looked := Looked + 1;
               declare
                  Low : Float := Float'Last;
               begin
                  for Dy in -1 .. 0 loop
                     for Dx in -1 .. 0 loop
                        declare
                           Col : constant Castle.Geology.Column :=
                             Castle.Geology.Prepare_Column (W, I * Cell_M * 4 + Dx, J * Cell_M * 4 + Dy);
                        begin
                           Low := Float'Min (Low, Float (Integer'Max (Col.Solid, Col.Water_Top)) * 0.25);
                        end;
                     end loop;
                  end loop;
                  if Float (Z (J, I)) > Low then
                     Over := Over + 1;
                  end if;
                  Deepest := Float'Max (Deepest, Low - Float (Z (J, I)));
               end;
            end if;
         end loop;
      end loop;
      Check (Over = 0, "no corner of the sheet stands above the land as it was made (" & Img (Looked)
             & " corners against the block columns round them; the furthest under is " & Img (Deepest, 1) & " m)");
      --  and between its corners: every block column of every 61st cell that is not Wet, against the
      --  sheet as it is drawn there
      declare
         Cells_N, Columns, Above : Natural := 0;
         Least : Float := Float'Last;           --  the least the sheet is under a dry block column's top
      begin
         for J in 0 .. Cells - 1 loop
            for I in 0 .. Cells - 1 loop
               if (I + 7 * J) mod 61 = 0 and then not Wet (W, I, J) then
                  Cells_N := Cells_N + 1;
                  for By in J * Cell_M * 4 .. (J + 1) * Cell_M * 4 - 1 loop
                     for Bx in I * Cell_M * 4 .. (I + 1) * Cell_M * 4 - 1 loop
                        declare
                           Col : constant Castle.Geology.Column := Castle.Geology.Prepare_Column (W, Bx, By);
                           Top : constant Float := Float (Col.Solid) * 0.25;
                           Zs  : Float := Float'First;
                        begin
                           --  (the sheet over the whole of the block column: at its four corners)
                           for Dy in 0 .. 1 loop
                              for Dx in 0 .. 1 loop
                                 Zs := Float'Max (Zs, Sheet_Z (W, Float (Bx + Dx) * 0.25, Float (By + Dy) * 0.25));
                              end loop;
                           end loop;
                           Columns := Columns + 1;
                           Least := Float'Min (Least, Top - Zs);
                           if Zs >= Top then
                              Above := Above + 1;
                           end if;
                        end;
                     end loop;
                  end loop;
               end if;
            end loop;
         end loop;
         Check (Above = 0 and then Least >= 0.2 and then Cells_N > 1_000,
                "the sheet lies under the land between its corners too: under every one of " & Img (Columns)
                & " block columns of " & Img (Cells_N) & " dry cells, by " & Img (Least, 2) & " m at the least");
      end;
      for J in 0 .. Cells - 1 loop
         for I in 0 .. Cells - 1 loop
            By_Class (Class'Val (Natural (C (J, I).A) / Class_Step)) := @ + 1;
            if Castle.Flora.Tree_At (W, I, J).Valid then
               Trees := Trees + 1;
               if Class'Val (Natural (C (J, I).A) / Class_Step) in Broadleaf | Aspen | Conifer then
                  Crowns := Crowns + 1;
               end if;
            end if;
            if W.Water (Castle.Fields.Idx (I * Cell_M + 2, J * Cell_M + 2)) > 0.0 then
               Wet_N := Wet_N + 1;
               if Class'Val (Natural (C (J, I).A) / Class_Step) = Open_Water then
                  Wet_Cells := Wet_Cells + 1;
               end if;
            end if;
         end loop;
      end loop;
      Check (By_Class (Open_Water) > 0 and then Wet_Cells * 10 >= Wet_N * 8
             and then Crowns + By_Class (Open_Water) >= Trees and then Crowns <= Trees
             and then By_Class (Turf) > By_Class (Bare),
             "a cell is what is seen on it: of " & Img (Natural'(Cells * Cells)) & ", turf " & Img (By_Class (Turf)) & ", bare "
             & Img (By_Class (Bare)) & ", broadleaf " & Img (By_Class (Broadleaf)) & ", aspen " & Img (By_Class (Aspen))
             & ", conifer " & Img (By_Class (Conifer)) & ", open water " & Img (By_Class (Open_Water))
             & " (" & Img (Trees) & " of the generator's trees; " & Img (Wet_Cells) & " of the " & Img (Wet_N)
             & " cells whose middle the map has under water)");
      Check (Seconds < 5.0, "worked out in " & Img (Seconds, 2) & " s on one thread");
      Castle.Textures.Free (Set);
   end;

   Castle.Mesher.Free (Clean);
   if Fails = 0 then
      Put_Line ("all checks passed");
   else
      Put_Line (Img (Fails) & " checks FAILED");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;

   --  The veins nearest the default view, for the visual test.
   for K in Deposit_Kind range Coal_Vein .. Iron_Vein loop
      declare
         Best : Natural := 0;
         D2   : Float := Float'Last;
      begin
         for I in W.Deposits'Range loop
            if W.Deposits (I).Kind = K then
               declare
                  D : constant Float := (W.Deposits (I).Cx - 1_184.0) ** 2 + (W.Deposits (I).Cy - 1_088.0) ** 2;
               begin
                  if D < D2 then
                     D2 := D;
                     Best := I;
                  end if;
               end;
            end if;
         end loop;
         if Best > 0 then
            Put_Line ("nearest " & Deposit_Kind'Image (K) & ": outcrop at " & Img (W.Deposits (Best).Cx, 0) & ","
                      & Img (W.Deposits (Best).Cy, 0) & ", heading " & Img (W.Deposits (Best).Ca, 2) & ","
                      & Img (W.Deposits (Best).Sa, 2) & ", reach " & Img (W.Deposits (Best).Reach, 0)
                      & " m, deepest cover " & Img (W.Deposits (Best).Deepest, 0) & " m");
         end if;
      end;
   end loop;
end Edit_Check;
