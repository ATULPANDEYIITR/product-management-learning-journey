#include <array>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <stdexcept>
#include <string>
#include <vector>
using namespace std;

/* Day 120: Product Leadership Mastery. Integrated leadership review. */
struct Result { double score=0; vector<string> missing,development,critical; string decision; };
class LeadershipReview {
 static constexpr size_t N=7;
 const array<string,N> names={{"Strategy and portfolio stewardship","Customer and market understanding","Product delivery and execution","Data and decision science","Financial stewardship","Team leadership and influence","Responsible governance and risk"}};
 const array<double,N> weights={{20.0,15.0,15.0,15.0,15.0,10.0,10.0}};
 const array<double,N> scores={{85.0,82.0,78.0,75.0,72.0,80.0,78.0}};
 const array<bool,N> evidence={{true,true,true,true,true,true,true}};
public:
 Result evaluate() const {
  Result r; double total=0,weight=0;
  for(size_t i=0;i<N;++i){
   if(names[i].empty()||!isfinite(weights[i])||weights[i]<=0||!isfinite(scores[i])||scores[i]<0||scores[i]>100)
    throw invalid_argument("Invalid capability, weight, or score.");
   total+=weights[i]*scores[i];weight+=weights[i];
   if(!evidence[i])r.missing.push_back(names[i]);
   if(scores[i]<70)r.development.push_back(names[i]);
   if(scores[i]<35)r.critical.push_back(names[i]);
  }
  if(weight<=0)throw invalid_argument("Total weight must be positive.");
  r.score=total/weight;
  r.decision=(!r.missing.empty()||!r.critical.empty())?"BLOCK":
     (r.score>=80&&r.development.empty()?"READY FOR REVIEW":"DEVELOPMENT REQUIRED");
  return r;
 }
};
void show(const string& label,const vector<string>& values){
 cout<<label;if(values.empty())cout<<"None";
 for(size_t i=0;i<values.size();++i)cout<<(i?", ":"")<<values[i];cout<<'\n';
}
int main(){
 try{
  Result r=LeadershipReview().evaluate();
  cout<<string(76,'=')<<'\n'<<"DAY 120: PRODUCT LEADERSHIP MASTERY\n"<<string(76,'=')<<'\n';
  cout<<fixed<<setprecision(2)<<"Integrated leadership score : "<<r.score<<"/100\n";
  cout<<"Assessment status           : "<<r.decision<<'\n';
  show("Missing evidence             : ",r.missing);
  show("Development priorities       : ",r.development);
  show("Critical gaps                : ",r.critical);
  cout<<"\nCadence: weekly signals; monthly outcomes and team health; quarterly strategy and portfolio; annual vision and talent.\n";
  cout<<"This is a reflection tool, not a credential.\n";
 }catch(const exception& e){cerr<<"Review failed: "<<e.what()<<'\n';return 1;}
 return 0;
}
