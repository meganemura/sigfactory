# frozen_string_literal: true

require_relative "../../targets/gamma_split"
require_relative "../../../lib/sigfactory/plain"
require_relative "../../../lib/sigfactory/redefined"

# A paired research input only. Never rewrite an application's existing
# configuration or use this as evidence for excluding template execution.
module ConfigControl
  module_function

  def fragment(sentences)
    original = GammaSplit.withdraw("", sentences)
    alternative = original.gsub(/\bERB\b/) { '\x45RB' }
    first, second = [original, alternative].map { Sigfactory::Plain.withdrawn(_1) }
    raise "Changed obligations" unless first == second && first.map(&:last) == sentences
    [original, alternative]
  end

  def template_state(text)
    tree = Prism.parse(text)
    raise "Invalid control" unless tree.success?
    Sigfactory::Redefined.send(:templates, [["config/sigfactory.rb", tree.value]])
  end
end

if $PROGRAM_NAME == __FILE__
  original, alternative = ConfigControl.fragment(GammaSplit.hypotheses)
  raise "Different original" unless File.read(ARGV.fetch(0)) == original
  p count: GammaSplit.hypotheses.size, old: ConfigControl.template_state(original),
    control: ConfigControl.template_state(alternative)
  File.open(ARGV.fetch(1), File::WRONLY | File::CREAT | File::EXCL, 0600) { _1.write(alternative) }
end
