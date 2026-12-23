separate (Castle.Herds)
package body Shelter is
   --  Only ask the colony about nearby frames. Eight-metre buckets wrap
   --  every 256 m. A distant alias still has to pass the bounds test.
   subtype Bucket is Integer range 0 .. 31;
   Nearby : array (Bucket, Bucket) of Unsigned_64;
   Active : Frames (1 .. Castle.Nav.Max_Drawn);
   N      : Natural := 0;
   Test   : Frame_Test;
   Retry  : Boolean := False;

   function Stack (V : Float) return Integer is (Integer (Float'Floor (V / 8.0)));
   function At_Frame (X, Y : Float) return Natural is
      Mask : Unsigned_64;
   begin
      if N = 0 then
         return 0;
      end if;
      Mask := Nearby (Stack (X) mod 32, Stack (Y) mod 32);
      for I in 1 .. N loop
         exit when Mask = 0;
         if (Mask and 1) /= 0
           and then abs (X - Active (I).Centre.X) <= Active (I).Bound + Wall_Clearance_M
           and then abs (Y - Active (I).Centre.Y) <= Active (I).Bound + Wall_Clearance_M
           and then Test (I, X, Y, Wall_Clearance_M)
         then
            return I;
         end if;
         Mask := Shift_Right (Mask, 1);
      end loop;
      return 0;
   end At_Frame;

   function Blocked (X, Y : Float) return Boolean is (N /= 0 and then At_Frame (X, Y) > 0);

   procedure Forget is
   begin
      N := 0;
      Test := null;
      Retry := False;
   end Forget;

   --  Only when a wall has gone up round this animal or an old save
   --  placed it indoors. Look outwards from its own feet for a dry exit
   --  near pad level. Never take a roof, a pocket or unheld terrain.
   function Outside (P : in out Vec3) return Boolean is
      I : constant Natural := At_Frame (P.X, P.Y);
      D : constant := 0.70710678;
      Directions : constant array (1 .. 8) of Vec3 :=
        [(1.0, 0.0, 0.0), (-1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, -1.0, 0.0),
         (D, D, 0.0), (-D, D, 0.0), (D, -D, 0.0), (-D, -D, 0.0)];
   begin
      if I = 0 then
         return False;
      end if;
      for Step in 1 .. 20 loop
         for V of Directions loop
            declare
               Q : Vec3 := P + V * (Castle.Nav.Cell_M * Float (Step));
            begin
               if Known (Q) and then In_Range (Q) then
                  Q.Z := Floor_Near (Q.X, Q.Y, Active (I).Centre.Z, Deer_Wade_B);
                  if Q.Z >= 0.0 and then Can_Leave (Q, Deer_Wade_B, Held => True) then
                     P := Q;
                     return True;
                  end if;
               end if;
            end;
         end loop;
      end loop;
      Retry := True;
      return False;
   end Outside;

   procedure Keep_Clear (List : Frames; Drawn_On : not null Frame_Test) is
   begin
      if List /= Active (1 .. N) or else Test /= Drawn_On then
         Test := Drawn_On;
         N := List'Length;
         Active (1 .. N) := List;
         Nearby := [others => [others => 0]];
         for I in List'Range loop
            if List (I).Bound > 0.0 then
               declare
                  C : Vec3 renames List (I).Centre;
                  R : constant Float := List (I).Bound + Wall_Clearance_M;
               begin
                  for X in Stack (C.X - R) .. Stack (C.X + R) loop
                     for Y in Stack (C.Y - R) .. Stack (C.Y + R) loop
                        declare
                           M : Unsigned_64 renames Nearby (X mod 32, Y mod 32);
                        begin
                           M := M or Shift_Left (1, I - 1);
                        end;
                     end loop;
                  end loop;
               end;
            end if;
         end loop;
      elsif not Retry then
         return;
      end if;
      Retry := False;
      for I in 1 .. N_Herds loop
         declare
            H : Herd_Rec renames Herds (I);
         begin
            if H.Used and then Outside (H.Node) then
               Break_Trail (H);
            end if;
         end;
      end loop;
      for K in 1 .. N_Deer loop
         if Deer (K).Alive and then Outside (Deer (K).Pos) then
            Deer (K).Prev := Deer (K).Pos;
         end if;
      end loop;
   end Keep_Clear;
end Shelter;
