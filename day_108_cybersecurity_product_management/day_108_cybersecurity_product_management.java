import java.util.ArrayList;
import java.util.List;

/* Day 108: Cybersecurity Product Management. Java 17 weighted evidence assessment. */
class Day108CybersecurityProductManagement {
    private record Factor(String name,double weight,double score,boolean evidence) {}
    private record Result(double score,String decision,List<String> missing,List<String> weak,List<String> critical) {}
    private static final List<Factor> FACTORS=List.of(
        new Factor("Threat modelling",20.0,72.0,true),
        new Factor("Authentication and identity",20.0,84.0,true),
        new Factor("Authorization boundaries",15.0,76.0,true),
        new Factor("Vulnerability management",15.0,58.0,true),
        new Factor("Security requirements",15.0,80.0,true),
        new Factor("Incident readiness",15.0,65.0,true)
    );
    private static Result evaluate(List<Factor> factors) {
        if(factors==null||factors.isEmpty()) throw new IllegalArgumentException("At least one factor is required.");
        List<String> names=new ArrayList<>(),missing=new ArrayList<>(),weak=new ArrayList<>(),critical=new ArrayList<>();
        double total=0,weightTotal=0;
        for(Factor f:factors) {
            if(f.name()==null||f.name().isBlank()||names.contains(f.name())) throw new IllegalArgumentException("Blank or duplicate factor.");
            names.add(f.name());
            if(!Double.isFinite(f.weight())||f.weight()<=0) throw new IllegalArgumentException("Invalid weight.");
            if(!Double.isFinite(f.score())||f.score()<0||f.score()>100) throw new IllegalArgumentException("Invalid score.");
            total+=f.weight()*f.score(); weightTotal+=f.weight();
            if(!f.evidence()) missing.add(f.name());
            if(f.score()<60) weak.add(f.name());
            if(f.score()<35) critical.add(f.name());
        }
        double score=total/weightTotal;
        String decision=(!missing.isEmpty()||!critical.isEmpty())?"BLOCK":
            (score>=80&&weak.isEmpty()?"PROCEED":"CONDITIONAL");
        return new Result(score,decision,missing,weak,critical);
    }
    private static void show(String label,List<String> values) {
        System.out.println(label+(values.isEmpty()?"None":String.join(", ",values)));
    }
    public static void main(String[] args) {
        try {
            Result r=evaluate(FACTORS);
            System.out.println("=".repeat(72));
            System.out.println("DAY 108: CYBERSECURITY PRODUCT MANAGEMENT");
            System.out.println("=".repeat(72));
            System.out.printf("Weighted score : %.2f/100%n",r.score());
            System.out.println("Recommendation : "+r.decision());
            show("Evidence gaps  : ",r.missing());
            show("Improvement gaps: ",r.weak());
            show("Critical gaps  : ",r.critical());
            System.out.println("\nReview factor evidence before acting.");
        } catch(IllegalArgumentException e) { System.err.println("Assessment failed: "+e.getMessage()); System.exit(1); }
    }
}
