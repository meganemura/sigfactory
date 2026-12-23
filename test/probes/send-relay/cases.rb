CASES = [
  ["packed relay", 'class Q; def get = keep(1); def poke(*a) = public_send(*a); private; def keep(value) = value; end', 'Q.new.poke(:send, :keep, "s")', "Q#keep"],
  ["forwarded relay", 'class Q; def get = keep(1); def poke(...) = public_send(...); private; def keep(value) = value; end', 'Q.new.poke(:send, :keep, "s")', "Q#keep"],
  ["public relay", 'class Q; def get = keep(1); def poke(name) = public_send(:send, name, "s"); private; def keep(value) = value || nil; end', "Q.new.poke(:keep)", "Q#keep"],
  ["computed relay", 'class Q; def get = keep(1); def poke(a, b) = public_send(a, b, "s"); private; def keep(value) = value || nil; end', "Q.new.poke(:send, :keep)", "Q#keep"],
  ["double send", 'class Q; def get = keep(1); def poke(a, b) = send(a, b, "s"); private; def keep(value) = value || nil; end', "Q.new.poke(:send, :keep)", "Q#keep"]
].freeze
