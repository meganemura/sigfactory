# frozen_string_literal: true

# Asks LiteralConstants alone for the type of the constant in each form of
# shop_cases.rb. A probe reads the constant through a method, and another
# rule may take that method's type away while the constant keeps its own.
# Run it with the checkout's bundle: ruby types.rb CHECKOUT
$LOAD_PATH.unshift File.join(File.expand_path(ARGV.fetch(0)), "lib")
require "sigfactory"
require "sigfactory/literal_constants"
eval File.read(File.join(__dir__, "shop_cases.rb")).sub(/^if ENV.*\z/m, "") # rubocop:disable Security/Eval
APP = {
  "app/models/narrow_probe.rb" => "class NarrowProbe\n  LIMIT = 90\n  def self.narrow_most = LIMIT\nend\n",
  "config/environment.rb" => "require_relative \"application\"\n",
  "config/application.rb" => "require_relative \"boot\"\n",
  "config/boot.rb" => "require \"bundler/setup\"\n"
}.freeze
FORMS.each do |name, files, _, value|
  ruby, others = files.partition { |path, text| path.match?(/\.(?:rb|rake)\z/) || text.start_with?(SHEBANG) }.map(&:to_h)
  type = Sigfactory::LiteralConstants.types(APP.merge(ruby), [], others.reject { |path, _| path.end_with?(".md") }.values)["NarrowProbe::LIMIT"]
  puts "#{type.nil? ? "untyped" : value == "90" ? "ok     " : "WRONG  "} #{name}: #{type.inspect}"
end
