# frozen_string_literal: true

# A list or a hash that `x ||= V` or `x &&= V` keeps, and that something changes afterwards by another name.
# One plain project a form; bin/probe holds the type to Ruby's value.
FIRSTS = { "one of two" => "@on ? [1] : nil", "kept in a variable" => "@held", "a parameter's" => "list", "a hash" => "@on ? { k: 1 } : nil", "a method's" => "found", "nil" => "nil", "an empty one" => "@on ? [] : nil" }.freeze
WRITES = {
  "or" => "x ||= [2]", "or another" => "x ||= @other", "and" => "x &&= [2]", "and itself" => "x &&= x", "or in a branch" => "x ||= [2] if @on", "or a write" => "x ||= (@other = [2])", "or, twice" => "x ||= nil\nx ||= [2]", "or a method's" => "x ||= found",
  "a copy of or" => "y = (x ||= [2])\nx = y", "and a method's" => "x &&= found"
}.freeze
CHANGES = {
  "itself" => "add(x)\nx", "the variable" => "@held << \"a\" if @held.is_a?(Array)\n@other << \"a\"\nx", "stored" => "@kept = x\nadd(@kept)\n@kept", "stored before" => nil, "a local" => "z = x\nadd(z)\nx", "in a list" => "add([x].first)\nx", "of a hash" => "x[:z] = \"a\" if x.is_a?(Hash)\nadd(x) if x.is_a?(Array)\nx",
  "by a block" => "x&.each { |one| add(x) if one == 1 && x.size < 3 }\nx", "handed out" => "@kept = x\nself.kept.push(\"a\")\nx", "a merge" => "x.is_a?(Hash) ? x.merge!(z: \"a\") : x.concat([\"a\"])\nx"
}.freeze
number = 0
forms = FIRSTS.flat_map do |first, value|
  WRITES.flat_map do |write, code|
    CHANGES.map do |change, use|
      use ? body = "x = #{value}\n#{code}\n#{use}" : body = "x = #{value}\n@kept = x\n#{code}\nadd(x)\n@kept"
      number += 1
      klass = "Kl#{number}"
      text = "class #{klass}\n  attr_reader :kept\n  def initialize\n    @on = true\n    @held = [1]\n    @other = [2]\n  end\n  def pick(list = [1])\n#{body.gsub(/^/, "    ")}\n  end\n  def found = [3]\n  private def add(all) = all.is_a?(Array) ? all << \"a\" : (all[:z] = \"a\" if all)\nend\n"
      ["#{first} / #{write} / #{change}", text, "#{klass}.new.pick", "#{klass}#pick"]
    end
  end
end
chance = Random.new(Integer(ENV.fetch("SEED", "1")))
CASES = forms.sample(Integer(ENV.fetch("COUNT", "120")), random: chance).freeze
