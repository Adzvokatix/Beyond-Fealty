--  A landing can cut the lane at the foot of an older house, even
--  when the two sites do not touch. Follow the actual paving to that
--  bank. The new crew works there, but the old yard determines the
--  shape of each lift. Read it again on arrival, after reload and
--  after every stroke. There is no saved list of speculative cuts.
separate (Castle.Colony)
procedure Across_Landing
  (H : Positive; Visit : not null access procedure (K : Positive; U, V, Pu, Pv : Integer))
is
   F : CB.House renames Houses (H).F;
   Margin : constant Natural := (if Meet_On then Meet_Reach_B - 1 else 0);

   procedure Bank (K : Positive; Along, Run : Integer) is
      G : CB.House renames Houses (K).F;
   begin
      if not Houses (K).Pad_Done or else Houses (K).Raze or else Is_Store (G) or else G.Fitted then
         return;
      end if;
      --  The outer lift first. A cap can be lowered only after
      --  the adjoining higher course no longer needs its support.
      for D in 1 .. Site_In_Rings_B loop
         declare
            X : constant Integer := H_X (F, Along, -Run - D);
            Y : constant Integer := H_Y (F, Along, -Run - D);
            U : constant Integer := H_U (G, X, Y);
            V : constant Integer := H_V (G, X, Y);
            Z : constant Integer := Top_By (X, Y, G.Pad - 1);
         begin
            exit when not Yard_Plain (G, U, V) or else Z < 0 or else Mat (X, Y, Z) /= Fieldstone;
            declare
               P : constant Column_Plan := Plan_Of (K, U, V);
               function Supported (Bx, By : Integer) return Boolean is
                 (Top_By (Bx, By, Z) <= P.Top + Square_Lift_B);
            begin
               if P.Top < Z and then (for all R in P.Top + 1 .. Z => Mat (X, Y, R) = Fieldstone)
                 and then Supported (X - 1, Y) and then Supported (X + 1, Y)
                 and then Supported (X, Y - 1) and then Supported (X, Y + 1)
               then
                  Visit (K, U, V, Along, Far_Bank_V);
               elsif P.Top = Z and then (for some R in P.Stone .. Z => Mat (X, Y, R) /= Fieldstone)
                 and then (for all R in P.Stone .. Z => Mat (X, Y, R) in Fieldstone | Dirt | Grass | Sand | Gravel | Clay)
               then
                  Visit (K, U, V, Along, Far_Bank_V);
               end if;
            end;
         end;
      end loop;
   end Bank;
begin
   for U in Way_Lo (F) - Margin .. Way_Hi (F) + Margin loop
      declare
         Start : constant Integer := Integer'Max (F.Door_Run, Front_Of (F, U));
         Near  : Integer := F.Pad - 1;
         Run   : Integer := Start;
      begin
         for T in Start + 1 .. Start + Landing_Deep_B loop
            declare
               X : constant Integer := H_X (F, U, -T);
               Y : constant Integer := H_Y (F, U, -T);
               Z : constant Integer := Ground_Row (X, Y, Near);
            begin
               exit when Z < 0 or else abs (Z - Near) > 12 or else Mat (X, Y, Z) /= Footpath
                 or else Zone_Of_Block (X, Y) /= 0;
               Near := Z;
               Run := T;
            end;
         end loop;
         if Run > Start then
            declare
               K : constant Natural := Site_Of_Block (H_X (F, U, -Run - 1), H_Y (F, U, -Run - 1), But => H);
            begin
               if K > 0 then
                  Bank (K, U, Run);
               end if;
            end;
         end if;
      end;
   end loop;
end Across_Landing;
