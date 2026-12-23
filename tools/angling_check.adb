--  Rod custody is independent of a particular worker assignment, the
--  fish in the stores, and the lifetime of the player's bank order.
with Ada.Text_IO; use Ada.Text_IO;
with Castle.Angling;
with Castle.Climate;
with Castle.Surface_Ice;
with Castle.Tiling_Noise;
with Interfaces;
with Castle.Math; use Castle.Math;
with Castle.Serfs;

procedure Angling_Check is
   package A renames Castle.Angling;
   package S renames Castle.Serfs;
   use type A.Step;
   use type A.Loan;
   Kit : A.Rods;
   Grounds : A.FG.Grounds;
   Ground : constant Vec3 := (1231.75, 1003.75, 16.5);
   Spare : constant A.Loan := (others => <>);
   function Sound return Boolean is (A.Valid (Kit, Grounds, Members => 27));
   procedure Require (Test : Boolean; Why : String) is
   begin
      if not Test then
         raise Program_Error with Why;
      end if;
   end Require;

   procedure Ice_At_Float is
      package N renames Castle.Tiling_Noise;
      package C renames Castle.Climate;
      use type Interfaces.Unsigned_8;
      Day : constant Long_Float := 40.0 * 24.0;
      S, Again : C.State;
      function Covered (Cover : Float) return Boolean is
        (Castle.Surface_Ice.Frozen (1, Cover, Ground.X, Ground.Y));
   begin
      --  The original R8 field, including the two edges of the tile.
      Require (N.Texel (1, 0, 0) = 165 and then N.Texel (1, 57, 48) = 103
               and then N.Texel (1, 255, 255) = 167, "weather texture changed");
      Require (N.Sample (1, 0.0, 1.0) = N.Sample (1, 1.0, 0.0)
               and then N.Sample (1, -0.25, 0.5) = N.Sample (1, 0.75, 0.5)
               and then abs (N.Sample (1, 0.5 / 256.0, 0.5 / 256.0) * 255.0 - 165.0) < 0.0001,
               "ice sample crossed a texture seam");
      Require (not Covered (0.0) and then Covered (1.0)
               and then not Covered (0.208) and then Covered (0.210),
               "float at the edge of the ice");
      C.Start (S, 1, 19.0 * 24.0 + 7.0);
      C.Advance (S, 1, Day + 6.875);
      Require (not Covered (S.Ice), "open before the frost");
      Again := S;
      C.Advance (S, 1, Day + 7.0);
      Require (Covered (S.Ice), "frozen on a cold autumn morning");
      C.Advance (S, 1, Day + 10.25);
      C.Advance (Again, 1, Day + 10.25);
      Require (not Covered (S.Ice) and then Again.Ice = S.Ice, "thaw after an interrupted weather step");
      Put_Line ("PASS ice closed a float at seven and cleared it again that morning");
   end Ice_At_Float;
begin
   Ice_At_Float;
   Grounds (4).Count := 2;
   Require (Sound and then A.All_In (Kit) and then A.Held_By (Kit, 5) = 0, "empty rack record");
   Kit (1) := (Doing => A.Taking, Hand => 10, Bank => 4, Place => 2, others => <>);
   Kit (2) := (Doing => A.Watching, Hand => 23, Bank => 4, Place => 1, others => <>);
   Require (Sound and then not A.All_In (Kit) and then A.Held_By (Kit, 10) = 1
            and then A.Held_By (Kit, 23) = 2 and then not A.Free (Kit, 4, 2), "crossed claims");
   Kit (2).Place := 2;
   Require (not Sound, "both on the same spot");
   Kit (2).Place := 1;
   Kit (1).Hand := 23;
   Require (not Sound, "two rods on one person");
   Kit (1).Hand := 28;
   Require (not Sound, "missing person");
   Kit (1).Hand := 10;
   Grounds (4).Count := 1;
   Require (not Sound, "bank missing second stance");
   Grounds (4).Count := 2;
   A.Withdraw (Kit, 3);
   Require (not A.Free (Kit, 4, 1) and then Sound, "another order was affected");
   A.Withdraw (Kit, 4);
   Grounds (4).Count := 0;
   Require (Sound and then A.Free (Kit, 4, 1) and then A.Free (Kit, 4, 2), "withdraw both places");
   Grounds (4).Count := 2;
   Require (Kit (1).Bank = 0 and then Kit (2).Bank = 0 and then not A.All_In (Kit),
            "slot reuse revived old authority or moved a rod");
   Put_Line ("PASS one rod per hand and per place, withdrawal and immediate replacement");

   for Frame in 0 .. 100 loop
      declare
         T : constant Float := Float (Frame) / 100.0;
         R : A.Loan;
      begin
         Require (A.In_Hand (A.Taking, T) = S.Rod_In_Hand (S.Take_Rod, T)
                  and then A.In_Hand (A.Putting_Back, T) = S.Rod_In_Hand (S.Return_Rod, T),
                  "hands and ownership disagree at frame" & Frame'Image);
         R := (Doing => A.Taking, Hand => 10, others => <>);
         A.Let_Go (R, Ground, T);
         Require ((if T < 0.30 then R = Spare else R.Doing = A.Dropped and then R.Loose = Ground),
                  "interrupted lift");
         R := (Doing => A.Putting_Back, Hand => 10, others => <>);
         A.Let_Go (R, Ground, T);
         Require ((if T >= 0.70 then R = Spare else R.Doing = A.Dropped and then R.Loose = Ground),
                  "interrupted return");
      end;
   end loop;
   Put_Line ("PASS simulation and visible hand agree through both transfers");

   A.Let_Go (Kit (2), Ground, 0.8);
   Require (Kit (2).Doing = A.Dropped and then Kit (2).Hand = 0 and then Sound, "lost on the bank");
   Kit (2).Hand := 14;
   Kit (2).Doing := A.To_Dropped;
   A.Let_Go (Kit (2), Ground + (5.0, 2.0, 0.0), 0.9);
   Require (Kit (2).Loose = Ground and then Sound, "the distant rod moved with an interrupted rescuer");
   Kit (2).Hand := 14;
   Kit (2).Doing := A.Picking_Up;
   A.Let_Go (Kit (2), Ground + (0.0, 0.25, 0.0), 0.7);
   Require (Kit (2).Loose.Y = Ground.Y + 0.25 and then Sound, "a carried rod stayed by the water");
   Kit (2).Loose.Z := 0.0;
   Require (not Sound, "unlocated rod");
   Put_Line ("PASS interrupted recovery preserved the actual drop point");

   Kit := [others => Spare];
   Kit (1) := (Doing => A.To_Lake, Hand => 6, Lake => 12, others => <>);
   Kit (2) := (Doing => A.Watching, Hand => 10, Lake => 13, others => <>);
   Require (Sound and then A.Seeking (A.To_Lake), "independent lake approaches");
   Kit (2).Lake := 12;
   Require (not Sound, "two claims on the same hooks");
   Kit (2).Lake := 13;
   Kit (2).Bank := 4;
   Kit (2).Place := 1;
   Require (not Sound, "one rod on a stream and a lake");
   Kit (2) := Spare;
   for Step in A.Step loop
      case Step is
         when A.Outing | A.To_Lake | A.Landing | A.To_Door .. A.Hanging =>
            Kit (1) := (Doing => Step, Hand => 6, Lake => 12, others => <>);
            Require (Sound, "lost lake loan at " & Step'Image);
            A.Let_Go (Kit (1), Ground, 0.9);
            Require (Sound and then (if A.Seeking (Step) then Kit (1).Lake = 0
                                     else Kit (1).Lake = 12 and then A.On_Line (Kit (1))),
                     "lost or unearned lake fish at " & Step'Image);
         when others => null;
      end case;
   end loop;
   Kit (1) := (Doing => A.Picking_Up, Loose => Ground, Hand => 4, Lake => 12, others => <>);
   A.Let_Go (Kit (1), Ground + (0.0, 0.25, 0.0), 0.20);
   Require (Sound and then A.On_Line (Kit (1)) and then Kit (1).Loose = Ground,
            "a failed rescue detached the line");
   Kit (1) := (Doing => A.Hanging, Hand => 4, others => <>);
   Require (not Sound, "hanging a stream catch");
   Kit (1) := (Doing => A.Putting_Back, Hand => 4, Lake => 12, others => <>);
   Require (not Sound, "returning a rod before emptying the line");
   Put_Line ("PASS one loan per lake lot, only committed fish survive an interruption");
end Angling_Check;
