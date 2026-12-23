separate (Castle.Colony)
procedure Step_Fetch (I : Positive) is
   M  : Member renames Band (I);
   Ok : Boolean;
begin
   if M.Fetch = Fish then
      Lake_Collections.Step (I);
      return;
   end if;
   case M.State is
      when To_Source =>
         Keep_Route_Good (M, Ok);
         declare
            --  stone: the spot beside the boulder; the rest: the thing itself
            Stop_At : constant Vec3 := (if M.Fetch = Stone then M.Goal else Centre_Of (M.Tgt));
         begin
            if not Ok or else not Source_At (M.Fetch, M.Tgt) then
               if M.Fetch = Apples and then M.Tree > 0 then
                  --  An interrupted trip must free the tree. Use the
                  --  same failure key as the next search for fruit.
                  Remember_Failure (M, Tree_Base_Id + M.Tree);
                  Release (M, I);
               elsif not Ok then
                  Remember_Failure (M, Source_Id (M.Tgt));
               end if;
               M.State := Idle;
               M.Wait := 0.3;
            elsif Walk (M, Stop_At, (case M.Fetch is
                                        when Stone => 0.25,
                                        when Straw => (if Sickles and then Stop_At.Z < M.Pos.Z - 0.125 then 0.0 else 0.45),
                                        when Vegetables => 0.45,
                                        when Sticks | Apples => 1.1,
                                        when others => 0.5))
            then
               if M.Fetch = Straw and then Sickles and then not Within_Sweep (M.Pos, Stop_At) then
                  --  A route ending beside an inaccessible bank is
                  --  not permission to cut across it.
                  Remember_Failure (M, Source_Id (M.Tgt));
                  M.State := Idle;
                  M.Wait := 0.3;
               else
                  M.State := Gathering;
                  M.Work := 0.0;
                  M.Spot := Centre_Of (M.Tgt);
               end if;
            end if;
         end;

      when Gathering =>
         pragma Assert (not Sickles or else M.Fetch /= Straw or else M.Gear (EQ.Sickle));
         M.Work := M.Work + Tick_S * Work_Rate (M, Work_For (M.Fetch));
         if M.Work >= Fetch_S (M.Fetch) and then M.Fetch = Apples then
            M.Work := 0.0;
            if M.Tree > 0 and then Apples_On (M.Tree) > 0 then
               Pick_Apple (M.Tree);
               M.Carry := Apples;
               M.Carried := M.Carried + 1;
            end if;
            if M.Carried >= Carry_Limit (Apples) or else M.Tree = 0 or else Apples_On (M.Tree) = 0
              or else Has_Its_Fill (M)
            then
               Release (M, I);
               M.State := Idle;
               M.Wait := 0.3;
            end if;
         elsif M.Work >= Fetch_S (M.Fetch) then
            M.Work := 0.0;
            if M.Fetch = Straw then
               M.Tgt := Cut_Block (M.Tgt);
            end if;
            if Source_At (M.Fetch, M.Tgt) then
               --  wild grain: the stalk cut to the ground, its grain kept with the straw
               if M.Fetch = Straw and then Mat (Integer (M.Tgt.X), Integer (M.Tgt.Y), Integer (M.Tgt.Z)) = Wild_Grain
               then
                  M.Grain := M.Grain + Grain_Per_Plant;
                  for Up in 1 .. 3 loop
                     exit when Mat (Integer (M.Tgt.X), Integer (M.Tgt.Y), Integer (M.Tgt.Z) + Up) /= Wild_Grain;
                     Write_Src (Integer (M.Tgt.X), Integer (M.Tgt.Y), Integer (M.Tgt.Z) + Up, Air_Block);
                  end loop;
               end if;
               if M.Fetch in Straw | Stone | Vegetables then   --  cut, prised off, pulled
                  Write_Src (Integer (M.Tgt.X), Integer (M.Tgt.Y), Integer (M.Tgt.Z), Air_Block);
               end if;
               if M.Fetch = Vegetables then
                  Remember_Pulled (M.Tgt);
               end if;
               M.Carry := M.Fetch;
               M.Carried := M.Carried + 1;
               if M.Fetch = Stone then
                  Used_Tool (M, EQ.Pickaxe);
               elsif M.Fetch = Water then
                  Used_Tool (M, EQ.Bucket);
                  if Drinking_Water then
                     Drawn_Pails := Drawn_Pails + 1;
                  end if;
               elsif Sickles and then M.Fetch = Straw then
                  Used_Tool (M, EQ.Sickle);
               end if;
            end if;
            if Worn (M, EQ.Pickaxe) or else Worn (M, EQ.Bucket) or else Worn (M, EQ.Sickle)
              or else M.Carried >= Carry_Limit (M.Fetch) or else Has_Its_Fill (M)
              or else (M.Use_For = For_Door and then M.Fetch = Straw and then Enough_Thatch (M))
              or else (M.Use_For = For_Bed and then M.Carried >= Bed_Straw)       --  (a bed's worth, and no more)
            then
               M.State := Idle;
               M.Wait := 0.3;
            elsif Next_Near (I) then
               M.Spot := Centre_Of (M.Tgt);
            else
               M.State := Idle;                       --  more of it further off, or home
               M.Wait := 0.2;
            end if;
         end if;

      when others =>
         null;
   end case;
end Step_Fetch;
