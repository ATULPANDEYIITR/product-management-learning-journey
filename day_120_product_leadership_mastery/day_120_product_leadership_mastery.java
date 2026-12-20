import java.util.ArrayList;
import java.util.List;

/* Day 120: Product Leadership Mastery. Integrated leadership review. */
class Day120ProductLeadershipMastery {
 private record Capability(String name,double weight,double score,boolean evidence){}
 private record Result(double score,String decision,List<String> missing,List<String> development,List<String> critical){}
 private static final List<Capability> CAPABILITIES=List.of(
  new Capability("Strategy and portfolio stewardship",20.0,85.0,true),
  new Capability("Customer and market understanding",15.0,82.0,true),
  new Capability("Product delivery and execution",15.0,78.0,true),
  new Capability("Data and decision science",15.0,75.0,true),
  new Capability("Financial stewardship",15.0,72.0,true),
  new Capability("Team leadership and influence",10.0,80.0,true),
  new Capability("Responsible governance and risk",10.0,78.0,true)
 );
 private static Result assess(List<Capability> items){
  if(items==null||items.isEmpty())throw new IllegalArgumentException("At least one capability is required.");
  List<String> names=new ArrayList<>(),missing=new ArrayList<>(),development=new ArrayList<>(),critical=new ArrayList<>();
  double total=0,weight=0;
  for(Capability x:items){
   if(x.name()==null||x.name().isBlank()||names.contains(x.name()))throw new IllegalArgumentException("Blank or duplicate capability.");
   names.add(x.name());
   if(!Double.isFinite(x.weight())||x.weight()<=0||!Double.isFinite(x.score())||x.score()<0||x.score()>100)throw new IllegalArgumentException("Invalid weight or score.");
   total+=x.weight()*x.score();weight+=x.weight();
   if(!x.evidence())missing.add(x.name());if(x.score()<70)development.add(x.name());if(x.score()<35)critical.add(x.name());
  }
  double score=total/weight;
  String decision=!missing.isEmpty()||!critical.isEmpty()?"BLOCK":
   (score>=80&&development.isEmpty()?"READY FOR REVIEW":"DEVELOPMENT REQUIRED");
  return new Result(score,decision,missing,development,critical);
 }
 private static void show(String label,List<String> values){System.out.println(label+(values.isEmpty()?"None":String.join(", ",values)));}
 public static void main(String[] args){
  try{
   Result r=assess(CAPABILITIES);
   System.out.println("=".repeat(76));System.out.println("DAY 120: PRODUCT LEADERSHIP MASTERY");System.out.println("=".repeat(76));
   System.out.printf("Integrated leadership score : %.2f/100%n",r.score());
   System.out.println("Assessment status           : "+r.decision());
   show("Missing evidence             : ",r.missing());
   show("Development priorities       : ",r.development());
   show("Critical gaps                : ",r.critical());
   System.out.println("\nCadence: weekly signals; monthly outcomes and team health; quarterly strategy and portfolio; annual vision and talent.");
   System.out.println("This is a reflection tool, not a credential.");
  }catch(IllegalArgumentException e){System.err.println("Review failed: "+e.getMessage());System.exit(1);}
 }
}
