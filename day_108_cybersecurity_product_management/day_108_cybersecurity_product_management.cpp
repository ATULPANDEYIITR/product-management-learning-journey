#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
using namespace std;

/* Day 108: Cybersecurity Product Management. C++17 weighted evidence assessment. */
struct Result { double score=0; vector<string> missing, weak, critical; string decision; };

class Assessment {
    static constexpr size_t N=6;
    const array<string,N> names={{"Threat modelling","Authentication and identity","Authorization boundaries","Vulnerability management","Security requirements","Incident readiness"}};
    const array<double,N> weights={{20.0,20.0,15.0,15.0,15.0,15.0}};
    const array<double,N> scores={{72.0,84.0,76.0,58.0,80.0,65.0}};
    const array<bool,N> evidence={{true,true,true,true,true,true}};
public:
    Result evaluate() const {
        Result r; double total=0, weightTotal=0;
        for(size_t i=0;i<N;++i) {
            if(names[i].empty() || !isfinite(weights[i]) || weights[i]<=0 ||
               !isfinite(scores[i]) || scores[i]<0 || scores[i]>100)
                throw invalid_argument("Invalid factor, weight, or score.");
            total += scores[i]*weights[i]; weightTotal += weights[i];
            if(!evidence[i]) r.missing.push_back(names[i]);
            if(scores[i]<60) r.weak.push_back(names[i]);
            if(scores[i]<35) r.critical.push_back(names[i]);
        }
        if(weightTotal<=0) throw invalid_argument("Total weight must be positive.");
        r.score=total/weightTotal;
        r.decision=(!r.missing.empty()||!r.critical.empty())?"BLOCK":
            (r.score>=80&&r.weak.empty()?"PROCEED":"CONDITIONAL");
        return r;
    }
};
void printList(const string& label,const vector<string>& v) {
    cout<<label;
    if(v.empty()) cout<<"None";
    for(size_t i=0;i<v.size();++i) cout<<(i?", ":"")<<v[i];
    cout<<'\n';
}
int main() {
    try {
        const Result r=Assessment().evaluate();
        cout<<string(72,'=')<<'\n'<<"DAY 108: CYBERSECURITY PRODUCT MANAGEMENT\n"<<string(72,'=')<<'\n';
        cout<<fixed<<setprecision(2)<<"Weighted score : "<<r.score<<"/100\n";
        cout<<"Recommendation : "<<r.decision<<'\n';
        printList("Evidence gaps  : ",r.missing);
        printList("Improvement gaps: ",r.weak);
        printList("Critical gaps  : ",r.critical);
        cout<<"\nReview factor evidence before acting.\n";
    } catch(const exception& e) { cerr<<"Assessment failed: "<<e.what()<<'\n'; return 1; }
    return 0;
}
