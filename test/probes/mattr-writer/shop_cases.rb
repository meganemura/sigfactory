# Run with --env SIGFACTORY_MATTR_WRITER=1: a writer that mattr_accessor defines and a computed
# define_method replaces. bin/probe prints the writer's generic result as `Value`, so read the run-time
# value against the argument the caller passes (1), not against the printed type.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {"app/models/conf_zero.rb"=>"module ConfZero\n  mattr_accessor :size\nend\n", "app/models/conf_three.rb"=>"module ConfThree\n  mattr_accessor :size\n  singleton_class.define_method(%w[size =].join) { |v| :odd }\nend\n", "app/models/conf_caller.rb"=>"class ConfCaller\n  def go\n    ConfZero.size = 1\n    ConfThree.size = 1\n  end\nend\n"}
}.freeze
CASES = [
  ["mw3 singleton_class.define_method of a computed name", nil, ":odd", "ConfThree.size="]
].freeze
