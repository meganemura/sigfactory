# frozen_string_literal: true

# A class that is extended with a module runs the module's methods itself, so a
# send of a computed name on the class hands them any value
# (Parameters.on_a_class?), wherever the extend is written. Each such send
# opens the methods of every module here, and leaves the control its type.
FORMS = [
  ["B", "extended", "class DeskB\n  extend CountB\nend\n", "DeskB.send(way, count)"],
  ["C", "included in the singleton class", "class DeskC\n  class << self\n    include CountC\n  end\nend\n", "DeskC.send(way, count)"],
  ["D", "extended by a method", "class DeskD\n  def self.late = extend(CountD)\nend\n", "DeskD.send(way, count)"],
  ["E", "a class below", "class DeskE\n  extend CountE\nend\nclass LowDeskE < DeskE\nend\n", "LowDeskE.send(way, count)"],
  ["F", "a class from a list", "class DeskF\n  extend CountF\nend\nclass LowDeskF < DeskF\nend\n", "[DeskF, LowDeskF].first.send(way, count)"],
  ["G", "a method object", "class DeskG\n  extend CountG\nend\n", "DeskG.method(way).call(count)"],
  ["H", "extended by a load hook", "class DeskH < ActionMailer::Base\nend\n", "DeskH.send(way, count)"]
].freeze
counted = ->(head, low) { "#{head}\n  def total = tally_#{low}(1)\n\n  private\n\n  def tally_#{low}(count) = count\nend\n" }
files = FORMS.flat_map do |name, _, desk, go|
  low = name.downcase
  [["app/models/count_#{low}.rb", counted["module Count#{name}", low]], ["app/models/desk_#{low}.rb", desk],
   ["app/models/go_#{low}.rb", "class Go#{name}\n  def go(way, count) = #{go}\nend\n"]]
end
SHOP = { "write" => files.to_h.merge("app/models/count_a.rb" => "class CountA\n  def plain = 7\nend\n",
                                     "config/initializers/count_h.rb" => "ActiveSupport.on_load(:action_mailer) { extend CountH }\n") }.freeze
CASES = [["XM control", nil, "7", "CountA#plain"],
         *FORMS.map { |name, form| ["XM #{form}", nil, "\"x\"", "Count#{name}#tally_#{name.downcase}(count)"] }].freeze
