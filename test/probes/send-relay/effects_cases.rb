CASES = [
  ["pack defines", 'class Q; def get = 1; def self.poke(*a) = public_send(*a); end', %q{Q.poke(:class_eval, "def get = 's'"); Q.new.get}],
  ["forward defines", 'class Q; def get = 1; def self.poke(...) = public_send(...); end', %q{Q.poke(:class_eval, "def get = 's'"); Q.new.get}]
].freeze
