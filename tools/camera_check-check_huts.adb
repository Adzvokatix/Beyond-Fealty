with Interfaces;
with Castle.Blocks; use Castle.Blocks;
with Castle.Chunks;
with Castle.Colony;
with Castle.Dims; use Castle.Dims;
with Castle.Edits;
with Castle.Fisher_Huts.Worksites;
with Castle.Fishing_Banks.Lake_Shores;
with Castle.Mesher;
with Castle.Render.Hovel_Turn;

separate (Camera_Check)
procedure Check_Huts is
   package B renames Castle.Buildings;
   package C renames Castle.Colony;
   package Cut renames Castle.Cutaway;
   package H renames Castle.Fisher_Huts;
   package M renames Castle.Mesher;
   package R renames Castle.Render;
   package Shore renames Castle.Fishing_Banks.Lake_Shores;
   use type Interfaces.Unsigned_32, B.Stage, B.Bay_End, R.Bay_Edge, M.Quad_Access;
   Work : Castle.Chunks.Stack_Work_Access := new Castle.Chunks.Stack_Work;

   procedure Check (Ok : Boolean; Why : String) is
   begin
      if not Ok then
         raise Program_Error with "hut turn: " & Why;
      end if;
   end Check;

   procedure Inspect (P : H.Plan) is
      F : B.House renames P.Frame;
      function Raw (U, V : Float) return Vec3 is
        (Center_M (F.Fx) + (U * Float (F.Ux) + V * Float (F.Vx)) * 0.25,
         Center_M (F.Fy) + (U * Float (F.Uy) + V * Float (F.Vy)) * 0.25, P.Centre.Z);
      View : C.House_View :=
        (Corner => [Raw (-0.5, -0.5), Raw (21.5, -0.5), Raw (21.5, 21.5), Raw (-0.5, 21.5)],
         Pivot => Raw (B.Pivot_U (F), B.Pivot_V (F)), Fitted => F.Fitted,
         Turn => Float (F.Turn) * Ada.Numerics.Pi / 4.0, others => <>);
      T : constant R.Turn := R.Hovel_Turn (View);
      Cs : constant Float := Cos (T.Radians);
      Sn : constant Float := Sin (T.Radians);
      Roof : constant Cut.Roof :=
        Cut.Of_Corners (1, View.Corner (1), View.Corner (2), View.Corner (3), View.Corner (4),
                        P.Centre.Z + Shore.Roof_M, T.Pivot, T.Radians);
      function Visible (A : Vec3) return Vec3 is
         D : constant Vec3 := A - T.Pivot;
      begin
         return (T.Pivot.X + Cs * D.X - Sn * D.Y, T.Pivot.Y + Sn * D.X + Cs * D.Y, A.Z);
      end Visible;
      function Close (A, B : Vec3) return Boolean is (Dot (A - B, A - B) < 0.001 ** 2);

      --  As in streaming, mesh detached blocks alone. The hut straddles
      --  stack boundaries. The paid floor belongs to the terrain pass.
      procedure Mesh_Frame (Roofed : Boolean) is
         Faces : array (Material) of Natural := [others => 0];
         Mesh : M.Mesh;
      begin
         for I in Integer (Float'Floor (T.X0 / 8.0)) .. Integer (Float'Floor (T.X1 / 8.0)) loop
            for J in Integer (Float'Floor (T.Y0 / 8.0)) .. Integer (Float'Floor (T.Y1 / 8.0)) loop
               M.Add_Frame (W, I, J, Work, Mesh);
               if Mesh.Solid /= null then
                  for Q of Mesh.Solid.all loop
                     declare
                        Mat : constant Material := Material'Val (Interfaces.Shift_Right (Q.W1, 8) and 127);
                     begin
                        Check ((Q.W1 and M.Frame_Bit) /= 0 and then Mat in Log | Plank | Daub | Thatch,
                               "ground mixed into frame");
                        Faces (Mat) := Faces (Mat) + 1;
                     end;
                  end loop;
               end if;
               M.Free (Mesh);
            end loop;
         end loop;
         Check (Faces (Log) > 0 and then Faces (Daub) > 0 and then (Faces (Thatch) > 0) = Roofed, "mesh phase");
      end Mesh_Frame;

      Started_Roof : Boolean := False;
      procedure Piece (X, Y, Z : Integer; Kind : Material; Stage : B.Stage; State : Natural) is
         A : constant Vec3 := (Center_M (X), Center_M (Y), Center_M (Z));
         U : constant Integer := (X - F.Fx) * F.Ux + (Y - F.Fy) * F.Uy;
         V : constant Integer := (X - F.Fx) * F.Vx + (Y - F.Fy) * F.Vy;
      begin
         if Kind = Air then
            return;
         elsif Stage = B.Floor then
            Check (Z = F.Pad - 1 and then Kind = T.Floor and then B.Under_Drawn (F, Float (U), Float (V)),
                   "floor turned twice");
            return;
         end if;
         Check (A.X >= T.X0 and then A.X < T.X1 and then A.Y >= T.Y0 and then A.Y < T.Y1 and then A.Z >= T.Z0,
                "piece outside the turn box");
         Check (Close (Visible (A), P.Centre + P.U * ((Float (U) - 10.5) * 0.25)
                       + P.V * ((Float (V) - 10.5) * 0.25) + (0.0, 0.0, A.Z - P.Centre.Z)), "off plan");
         if F.Fitted then
            if Stage = B.Roof and then not Started_Roof then
               Mesh_Frame (False);
               Started_Roof := True;
            end if;
            Castle.Edits.Set_Frame (X, Y, Z, (Kind, Interfaces.Unsigned_8 (State)));
         end if;
      end Piece;
      procedure Assemble is new B.Blueprint (Piece);
   begin
      Check (T.Fitted = F.Fitted and then T.Bay = R.No_Edge and then T.Floor = Footpath, "frame identity");
      for Stage in C.House_Phase loop
         View.Phase := Stage;
         Check (R.Hovel_Turn (View).Laid = (Stage not in C.Ground | C.Flooring), "early or missing floor");
      end loop;
      Check (Close (Visible (Raw (10.5, 0.0)), P.Threshold)
             and then Close (Cut.Home (Roof, P.Threshold), Raw (10.5, 0.0)), "door or cutaway");
      Check (Close (Visible (Raw (4.5, 0.0)), P.Threshold - P.U * 1.5)
             and then Close (Visible (Raw (21.0, 16.5)), P.Centre + P.U * 2.625 + P.V * 1.5), "window trim");
      for Rear in Boolean loop
         Check (Close (Visible (Raw (4.0, (if Rear then 24.5 else -3.5))),
                       H.Worksites.Ladder_Foot (P, Rear, C.Stand_Off_B)), "ladder");
      end loop;
      Assemble (F);
      if F.Fitted then
         Mesh_Frame (True);
         Castle.Edits.Clear;
      end if;
   end Inspect;
begin
   --  A camp with a projecting timber bay keeps its doorway on the
   --  road, including in the --turn-houses preview.
   declare
      F : constant B.House := B.Design (1, Lumber_Camp => True, With_Bay => True);
      Door : B.Opening renames F.Openings (1);
      X : constant Float := Float (F.W) * 0.25;
      Y : constant Float := Float (F.D) * 0.25;
      View : constant C.House_View :=
        (Corner => [(0.0, 0.0, 0.0), (X, 0.0, 0.0), (X, Y, 0.0), (0.0, Y, 0.0)],
         Pivot => ((B.Pivot_U (F) + 0.5) * 0.25, (B.Pivot_V (F) + 0.5) * 0.25, 0.0),
         Bay => F.Bay, others => <>);
      T : constant R.Turn := R.Hovel_Turn (View, Force => True);
   begin
      Check (T.Pivot = ((Float (Door.Offset) + Float (Door.Width) / 2.0) * 0.25, 0.125, 0.0)
             and then T.Bay = (if F.Bay = B.Left_Bay then R.Low_X else R.High_X)
             and then T.Radians = Ada.Numerics.Pi / 4.0, "camp door or bay");
   end;
   for I in Shore.Front_Way loop
      declare
         D : constant Flow_Dir := Flow_Dir (I);
         U : constant Vec3 := Normalize ((Float (Dir_DX (D)), Float (Dir_DY (D)), 0.0));
         V : constant Vec3 := (-U.Y, U.X, 0.0);
         O : constant Vec3 := (1811.0, 800.0, 21.0);
      begin
         Inspect (H.Design ((Result => Shore.Suitable, Way => I, Centre => O,
                             U => U, V => V, Landing => O - V * 4.0, others => <>)));
      end;
   end loop;
   Castle.Chunks.Free (Work);
   Put_Line ("Camp door, eight lake hut headings, partial and finished frames, eaves, trims and cutaway");
end Check_Huts;
