CASES = [
  ["multi result", 'class Q; def run(f); pair = (a,b = Integer("bad", exception: f), 2); keep(pair.first); end; private; def keep(value) = value; end', "Q.new.run(false)", "Q#keep"],
  ["multi index", 'class Q; def run(f); pair = (a,b = Integer("bad", exception: f), 2); keep(pair[0]); end; private; def keep(value) = value; end', "Q.new.run(false)", "Q#keep"],
  ["multi single", 'class Q; def run(f); keep((a,b = Integer("bad", exception: f))); end; private; def keep(value) = value; end', "Q.new.run(false)", "Q#keep"],
  ["multi known", 'class Q; def run; keep((a,b = Integer("1"))); end; private; def keep(value) = value; end', "Q.new.run", "Q#keep"]
].freeze
