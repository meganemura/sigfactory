# frozen_string_literal: true

# Writes the cases of cases.rb as files of a booted app, in the form of
# bin/probe: a plain project keeps each writer untyped, so only an app asks
# the rule. A case that names a method by a value reaches every class, so it
# gets a file of its own beside a control.
#
#   ruby booted.rb FOLDER && bundle exec bin/probe --checker scarp FOLDER/N.rb
load File.join(__dir__, "cases.rb")
folder = ARGV.fetch(0)
OPEN = /computed name|possible_method|method_added|refinement|of a dup/
control = ["control", "class Box\n  attr_writer :size\nend\n", "Box.new.public_send(:size=, 1)", "Box#size="]
alone, together = CASES.partition { _1.first.match?(OPEN) }
[[control, *together], *alone.map { [control, _1] }].each_with_index do |cases, n|
  files = {}
  rows = cases.each_with_index.map do |(name, text, call, target), at|
    # Each class gets a name and a file of its own, as Zeitwerk asks.
    own = text.scan(/^(?:class|module) (\w+)/).flatten.uniq
    renamed = ->(code) { code.gsub(/(?<!:)\b(#{own.join("|")})\b/) { "Kw#{at.to_s.tr("0-9", "a-j")}#{_1.downcase}".then { |all| all[0] + all[1..] } } }
    parts = text.split(/^(?=(?:class|module) )/)
    parts.group_by { _1[/\A(?:class|module) (\w+)/, 1] }.each do |const, each|
      files["app/models/#{renamed.(const).downcase}.rb"] = renamed.(each.join)
    end
    [name, nil, renamed.(call), renamed.(target)]
  end
  File.write(File.join(folder, "#{n}.rb"), "SHOP = { \"write\" => #{files.inspect} }.freeze\nCASES = #{rows.inspect}.freeze\n")
end
