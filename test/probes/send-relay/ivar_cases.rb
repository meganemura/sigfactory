CASES = [
  ["forwarded ivar setter", 'class Q; def initialize = @item = 1; def poke(...) = public_send(...); def get = @item; end', 'q = Q.new; q.poke(:instance_variable_set, :@item, "s"); q.get', "Q#get"],
  ["forwarded ivar arguments", 'class Q; def initialize = @item = 1; def poke(name, ...) = send(name, ...); def get = @item; end', 'q = Q.new; q.poke(:instance_variable_set, :@item, "s"); q.get', "Q#get"]
].freeze
