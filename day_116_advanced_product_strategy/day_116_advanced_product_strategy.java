import java.util.ArrayList;
import java.util.List;
/* Day 116: Advanced Product Strategy. Java 17 weighted evidence assessment. */
class Day116AdvancedProductStrategy{
 private record Factor(String name,double weight,double score,boolean evidence){}
 private record Result(double score,String decision,List<String> missing,List<String> weak,List<String> critical){}
 private static final List<Factor> FACTORS=List.of(
  new Factor("Distinctive customer value",20.0,82.0,true),
  new Factor("Network effects",15.0,72.0,true),
  new Factor("Switching costs and retention",15.0,70.0,true),
  new Factor("Data and learning advantage",15.0,68.0,true),
  new Factor("Ecosystem and platform leverage",15.0,75.0,true),
  new Factor("Strategic adaptability",20.0,80.0,true)
 );
 private static Result evaluate(List<Factor> items){
  if(items==null||items.isEmpty())throw new IllegalArgumentException("At least one factor is required.");
  List<String> names=new ArrayList<>(),missing=new ArrayList<>(),weak=new ArrayList<>(),critical=new ArrayList<>();
  double total=0,w=0;
  for(Factor f:items){
   if(f.name()==null||f.name().isBlank()||names.contains(f.name()))throw new IllegalArgumentException("Blank or duplicate factor.");
   names.add(f.name());
   if(!Double.isFinite(f.weight())||f.weight()<=0||!Double.isFinite(f.score())||f.score()<0||f.score()>100)throw new IllegalArgumentException("Invalid score or weight.");
   total+=f.weight()*f.score();w+=f.weight();
   if(!f.evidence())missing.add(f.name());if(f.score()<60)weak.add(f.name());if(f.score()<35)critical.add(f.name());
  }
  double score=total/w;String decision=!missing.isEmpty()||!critical.isEmpty()?"BLOCK":(score>=80&&weak.isEmpty()?"PROCEED":"CONDITIONAL");
  return new Result(score,decision,missing,weak,critical);
 }
 private static void show(String label,List<String> v){System.out.println(label+(v.isEmpty()?"None":String.join(", ",v)));}
 public static void main(String[] args){try{
  Result r=evaluate(FACTORS);System.out.println("=".repeat(72));System.out.println("DAY 116: ADVANCED PRODUCT STRATEGY");System.out.println("=".repeat(72));
  System.out.printf("Weighted score : %.2f/100%n",r.score());System.out.println("Recommendation : "+r.decision());
  show("Evidence gaps  : ",r.missing());show("Improvement gaps: ",r.weak());show("Critical gaps  : ",r.critical());
  System.out.println("\nReview evidence and assumptions before making a decision.");
 }catch(IllegalArgumentException e){System.err.println("Assessment failed: "+e.getMessage());System.exit(1);}}
}
