# frozen_string_literal: true

require_relative "mixin_branch"
require_relative "selector_replay"

lines = ["import MixinBranch", "open Sigfactory.MixinBranch",
         'def env : Sigfactory.MixinAlias.Env := fun n => if n == "Current" then some "original" else none']
plans = %w[Current New].repeated_permutation(2).to_a.product(%w[probe other], [false, true])
plans.each do |(left, right), name, overwrite|
  text = <<~RUBY
    New = Module.new
    if flag
      Saved = #{left}
    else
      Saved = #{right}
    end
    #{'remove_const(:Saved); Saved = New' if overwrite}
    Saved.define_method(:#{name}) { :changed }
  RUBY
  model = MixinBranch.extract(text, :flag) or raise text
  outcomes = [true, false, nil, 0].map do |flag|
    scope = Module.new
    original = scope.const_set(:Current, Module.new)
    host = Class.new { def probe = :base }
    host.prepend(original)
    scope.module_eval(text)
    host.new.probe == :base
  end
  raise text unless outcomes[0] == outcomes[3] && outcomes[1] == outcomes[2]
  lines << %Q(#guard check "probe" ["original"] env #{model} == #{outcomes.all?})
end
missing = MixinBranch.extract("if flag; Saved = Current; end; Saved.define_method(:other) { :x }", :flag) or raise
lines << %Q(#guard !check "probe" ["original"] env #{missing})
["if flag(); A = Current; end", "if flag; callback; end", "if flag; if flag; end; end",
 "if flag; else; callback; end", "if flag; elsif flag; end"].each do |text|
  raise text if MixinBranch.extract(text, :flag)
end
SelectorReplay.verify(lines)
puts "#{plans.size} diamonds, four Ruby values each, one missing binding and five refusals passed"
