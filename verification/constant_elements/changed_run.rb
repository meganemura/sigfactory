# frozen_string_literal: true

# Asks lib/sigfactory/literal_constants.rb of CHECKOUT for the type of Shop::KINDS in each form of changed_forms.rb, runs
# the form, and prints HOLE where the list or table then holds a value that its element type does not.
#
#   CHECKOUT=<sigfactory> bundle exec ruby changed_run.rb [--only WORD]
require "open3"
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib")
require "sigfactory/literal_constants"
READERS = %w[first second size min_by where create].freeze
only = ARGV[0] == "--only" ? ARGV[1] : nil
eval(File.read("#{__dir__}/changed_forms.rb")).each do |name, write, more, expression| # rubocop:disable Security/Eval
  next if only && !name.match?(only)

  shop = "class Shop\n  #{write}\nend\n"
  texts = { "lib/shop.rb" => shop, "lib/more.rb" => more, "lib/use.rb" => "#{expression}\n" }
  # The caller says which calls a definition of the texts may answer.
  answered = ->(call, *) { more.match?(/def (?:self\.)?#{Regexp.escape(call)}\b/) }
  type = Sigfactory::LiteralConstants.types(texts, [], [], answered:, readable: %w[Shop::KINDS Shop::OTHER])["Shop::KINDS"]
  show = "all = Shop::KINDS; puts \"HOLDS \" + [*(Hash === all ? [*all.values, all[:none]] : all)].compact.map { |one| one.class }.uniq.join(\",\")"
  real, = Open3.capture2e(RbConfig.ruby, "-W0", "-e", "#{shop}\n#{more}\n#{expression}\n#{show}")
  real = real[/^HOLDS (.*)/, 1] || "error: #{real.lines.first.to_s.strip[0, 80]}"
  hole = type && !type.include?("[untyped]") && !type.end_with?("untyped]") && real.split(",").any? { |one| !type.include?(one) }
  puts "#{(hole ? "HOLE" : "ok").ljust(5)}#{name.ljust(52)} #{type.inspect.ljust(36)} #{real}"
end
