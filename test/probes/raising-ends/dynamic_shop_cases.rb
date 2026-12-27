# frozen_string_literal: true

# The class includes the module, but a finished thread can also get it
# through the argument to lend. Its raise returns nil.
names = %w[Alpha Beta Gamma Delta Epsilon].product(%w[First Second Third Fourth]).map(&:join)
files = {}
rows = []
names.each_with_index do |name, i|
  path = name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase
  method = "shout_#{path}"
  body = ['open ? "a" : raise("shut")', 'return "a" if open; raise "shut"', 'unless open; raise "shut"; else "a"; end', 'if open; "a"; else raise("shut"); end'][i % 4]
  files["app/models/#{path}.rb"] = "module #{name}\n  def #{method}(open = false)\n    #{body}\n  end\nend\n"
  rows << ["Thread.new {}.join.extend(#{name}).#{method}", nil, "nil", "#{name}##{method}"]
end
files["app/models/lent.rb"] = <<~RUBY
  class Lent
    #{names.map { "include #{_1}" }.join("\n  ")}
    def lend(job, name) = job.extend(name)
    def own(open = true) = open ? "a" : raise("shut")
  end
RUBY
SHOP = { "write" => files }.freeze
CASES = rows + [["Lent.new.own", nil, '"a"', "Lent#own"]]
