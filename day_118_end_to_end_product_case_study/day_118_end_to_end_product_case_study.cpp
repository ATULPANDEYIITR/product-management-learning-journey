#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
using namespace std;
/* Day 118: End-to-End Product Case Study. C++17 weighted evidence assessment. */
struct Result{double score=0;vector<string> missing,weak,critical;string decision;};
class Assessment{
 static constexpr size_t N=8;
 const array<string,N> names={{"Discovery evidence","Problem validation","Target segment and value proposition","Solution design and PRD","Prioritization and roadmap","Analytics and success measures","GTM and launch readiness","Governance and risk"}};
 const array<double,N> weights={{15.0,15.0,10.0,15.0,15.0,15.0,10.0,5.0}};
 const array<double,N> scores={{82.0,78.0,80.0,75.0,72.0,70.0,68.0,75.0}};
 const array<bool,N> evidence={{true,true,true,true,true,true,true,true}};
public:
 Result evaluate()const{
  Result r;double total=0,w=0;
  for(size_t i=0;i<N;++i){
   if(names[i].empty()||!isfinite(weights[i])||weights[i]<=0||!isfinite(scores[i])||scores[i]<0||scores[i]>100)throw invalid_argument("Invalid factor, weight, or score.");
   total+=weights[i]*scores[i];w+=weights[i];
   if(!evidence[i])r.missing.push_back(names[i]);if(scores[i]<60)r.weak.push_back(names[i]);if(scores[i]<35)r.critical.push_back(names[i]);
  }
  if(w<=0)throw invalid_argument("Total weight must be positive.");
  r.score=total/w;r.decision=(!r.missing.empty()||!r.critical.empty())?"BLOCK":(r.score>=80&&r.weak.empty()?"PROCEED":"CONDITIONAL");
  return r;
 }
};
void show(const string& label,const vector<string>& v){cout<<label;if(v.empty())cout<<"None";for(size_t i=0;i<v.size();++i)cout<<(i?", ":"")<<v[i];cout<<'\n';}
int main(){try{
 Result r=Assessment().evaluate();cout<<string(72,'=')<<'\n'<<"DAY 118: END-TO-END PRODUCT CASE STUDY\n"<<string(72,'=')<<'\n';
 cout<<fixed<<setprecision(2)<<"Weighted score : "<<r.score<<"/100\n"<<"Recommendation : "<<r.decision<<'\n';
 show("Evidence gaps  : ",r.missing);show("Improvement gaps: ",r.weak);show("Critical gaps  : ",r.critical);
 cout<<"\nReview evidence and assumptions before making a decision.\n";
 }catch(const exception& e){cerr<<"Assessment failed: "<<e.what()<<'\n';return 1;}return 0;}
