with Castle.Poses;
with Castle.Cloth;

package Castle.Riding is
   function Saddle (Hip : Poses.Frame) return Poses.Frame;
   --  The saddle tree on the animated hindquarters. Used by rider,
   --  tack and cloth alike. All measurements in Folds are from here.
   function Folds (Top : Cloth.Row_Points; Seat : Poses.Frame; Scale, Down : Float) return Cloth.Grid;
end Castle.Riding;
