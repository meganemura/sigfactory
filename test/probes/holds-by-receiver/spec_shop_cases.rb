# frozen_string_literal: true

# A spec that the check reads mixes a module into a class of the app, or into
# one below it. RSpec's matcher has the same name as Ruby's `include`, and is
# a value there. One class per form, each with a module of its own, which
# gives "x" where the class gives 1. Low00 and Low01 have the matcher alone,
# and keep their type.
WAYS = {
  "Low00" => "RSpec.describe Low00 do\n  it { expect([1]).to include(one).and include(one) }\nend\n",
  "Low01" => "RSpec.describe Low01 do\n  it { expect([Loud01]).to include(Loud01).and include(Loud01) }\nend\n",
  "Low02" => "class Low02\n  include Loud02\nend\n",
  "Low03" => "class Lower03 < Low03\n  begin\n    include Loud03\n  rescue StandardError\n    nil\n  end\nend\n",
  "Low04" => "RSpec.describe Low04 do\n  it { expect(Class.new(Low04) { include Loud04 }.new.said).to eq(\"x\") }\nend\n",
  "Low05" => "Low05.class_eval { include Loud05 }\n"
}.freeze
SHOP = {
  "write" => WAYS.flat_map do |name, spec|
    under, loud = name.downcase, name.sub("Low", "Loud")
    [["app/models/#{under}_above.rb", "class #{name}Above\n  def one_#{under} = 1\nend\n"], ["app/models/#{under}.rb", "class #{name} < #{name}Above\n  def said = one_#{under}\nend\n"],
     ["app/models/#{loud.downcase}.rb", "module #{loud}\n  def one_#{under} = \"x\"\nend\n"], ["spec/models/#{under}_spec.rb", "require \"rails_helper\"\n#{spec}"]]
  end.to_h.merge("Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"spec\"\nend\n")
}.freeze
CASES = WAYS.keys.map { |name| [name, nil, %w[Low00 Low01].include?(name) ? "1" : "\"x\"", "#{name}#said"] }.freeze
