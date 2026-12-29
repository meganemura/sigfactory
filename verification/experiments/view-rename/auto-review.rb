require 'json'
require '/verification/targets/refusals'
rows=File.readlines('/cache/auto-refs').map{|s|JSON.parse(s)}
raise unless rows.map{|r|r['method']}==File.readlines('/tmp/asked',chomp:true)
p rows.map{|r|
 raise if r['error']
 l=r['lines']
 [l.filter_map{|v|v.dig('result','complete')}.any?,l.filter_map{|v|Refusals.kind(v['blocker']['reason']) if v['blocker']}.uniq,l.any?{|v|v.dig('assumption','reason')&.start_with?('the receiver has no type, and ')}]
}.tally.transform_values{|n|(100.0*n/File.read('/tmp/n').to_i).round(2)}
def accepted(rs)
 rs.select{|r|r['lines'].any?{|v|v.dig('result','complete')}&&r['lines'].none?{|v|v.dig('assumption','reason')&.start_with?('the receiver has no type, and ')}}.to_h{|r|[r["method"],r['lines'].filter_map{|l|l["reference"] if l.dig("reference","kind")=="test double"}]}
end
p same_mock_refs:accepted(rows)==accepted(File.readlines('/cache/refs').map{|s|JSON.parse(s)})
