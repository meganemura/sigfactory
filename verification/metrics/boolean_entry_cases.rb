CASES = ["", "Q.prepend(W)"].map.with_index do |pre,i|
 ["default#{i}", "module W; private; def flag(value: 'wrapper'); super; end; end; class Q; def read = flag; def explicit = flag(value: false); private; def flag(value: true) = value; end; #{pre}", "Q.new.read","Q#flag"]
end
