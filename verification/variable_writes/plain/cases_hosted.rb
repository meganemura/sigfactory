# The N cases of test/probes/write-reach/cases_names.rb, with another host of Keeps, so its hosts are not empty.
holder = Module.new
holder.module_eval(File.read(File.expand_path("../../../test/probes/write-reach/cases_names.rb", __dir__)))
MO = holder.const_get(:MO)
TIN = "class Tin\n  include Keeps\nend\n"
CASES = holder.const_get(:CASES).select { _1[1].include?(MO) }.map { |n, s, x, t| ["H " + n, s.sub(MO) { MO + TIN }, x, t] }
