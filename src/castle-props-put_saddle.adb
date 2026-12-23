separate (Castle.Props)
procedure Put_Saddle (Seat, Head_Bone : Frame; Rider : Frames; Mounted, Lord : Boolean; Down : Float) is
begin
   Put_In (Saddle_Seat (Lord), Seat);
   for Sd in Side loop
      declare
         S : constant Float := (if Sd = Left then -1.0 else 1.0);
         Hand : Frame renames Rider (if Sd = Left then Hand_L else Hand_R);
         Foot : Frame renames Rider (if Sd = Left then Foot_L else Foot_R);
         Bit : constant Vec3 := Place (Head_Bone, (S * 2.75, 7.0, 14.0));
         Loop_End : constant Vec3 := Place (Seat, (S * 3.8, 4.6, 1.4));
         Grip : constant Vec3 := (if Mounted then Place (Hand, (0.0, 0.0, -1.0)) else Loop_End);
         End_P : constant Vec3 := Grip + (Loop_End - Grip) * Down;
         Mid : constant Vec3 := (Bit + End_P) * 0.5 + Seat.X * (S * 0.13) - Seat.Z * 0.11;
         Hook : constant Vec3 := Place (Seat, (S * 6.15, 2.4, -1.0));
         Rest : constant Vec3 := Place (Seat, (S * 6.7, 2.4, -10.7));
         Boot : constant Vec3 :=
           (if Mounted then Place (Foot, (0.0, 1.25, -1.55)) else Rest);
         Weight : constant Float := Float'Min (1.0, Float'Max (0.0, (Down - (if Sd = Right then 0.0 else 0.35)) * 8.0));
         Tread : constant Vec3 := Boot + (Rest - Boot) * Weight;
         Arch : constant Vec3 := Tread + Seat.Z * 0.14;
         A : constant Vec3 := Tread - Seat.X * 0.081;
         B : constant Vec3 := Tread + Seat.X * 0.081;
      begin
         Put_Stretched (Tack_L (Rein), Bit, Mid);
         Put_Stretched (Tack_L (Rein), Mid, End_P);
         Put_Stretched (Tack_L (Rein), Hook, Arch);
         Put_Stretched (Tack_L (Rein), Arch, A);
         Put_Stretched (Tack_L (Rein), Arch, B);
         Put_Stretched (Tack_L (Rein), A, B);
      end;
   end loop;
end Put_Saddle;
