# frozen_string_literal: true

# Loaded into the sigfactory command by replay.rb: writes the classes behind
# a helper's _View interface into the signatures. It stands in for a rule
# that is not built, so that the rule can be measured; it is no draft of it.
# RULE says which: paper, one_def, or none.
require "sigfactory"
require "sigfactory/signatures"

module ViewList
  MARK = "%a{implemented_by: LISTED}\n"
  RULE = ENV.fetch("RULE", "paper")

  # The mark stands where nothing the texts show holds the module beside
  # the classes that include it (elsewhere?).
  module Marked
    def view_interface
      text = super
      return text if RULE == "none" || text.empty? || @writer.elsewhere?([@name])

      text.sub("\ninterface ", "\n#{MARK}interface ")
    end
  end

  # The classes the written signatures place below the module, in the mark's
  # place.
  def self.fill
    paths = Dir["sig/sigfactory/**/*.rbs"].select { File.read(_1).include?(MARK) }
    return if paths.empty?

    text = Dir["sig/**/*.rbs"].map { File.read(_1) }.join("\n")
    classes = text.scan(/^class (::[\w:]+)[^\n]*\n((?:  .*\n|\n(?=  ))*)/)
    paths.each do |path|
      File.write(path, File.read(path).gsub(/#{Regexp.escape(MARK)}interface (::[\w:]+)::_View\n/) do
        name = Regexp.last_match(1)
        below = classes.select { |_, body| body.match?(/^  include #{Regexp.escape(name)}$/) }.map(&:first).uniq
        "#{"%a{implemented_by: #{below.join(", ")}}\n" if below.any?}interface #{name}::_View\n"
      end)
    end
  end
end

writers = ObjectSpace.each_object(Class).select { _1.method_defined?(:view_interface, false) || _1.private_method_defined?(:view_interface, false) }
raise "one class writes the view interface, not #{writers.size}" unless writers.size == 1

writers.first.prepend(ViewList::Marked)
at_exit do
  if ViewList::RULE == "one_def"
    require_relative "one_def"
    OneDef.mark!
  end
  ViewList.fill
end
