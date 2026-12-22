# ChangedReads on a read inside a block with the change after the block.
# Run from the checkout: bundle exec ruby -Ilib PATH/changed_reads_forms.rb
require "sigfactory"; require "sigfactory/changed_reads"
P = "app/models/crate.rb"
ask = lambda do |body|
  text = "class Crate\n  def pack\n#{body.gsub(/^/, "    ")}\n  end\nend\n"
  calls = []
  walk = ->(n) { if n.is_a?(Prism::CallNode)
      r = { box: ["::Crate::_Record#box"], "box_id=": ["::Crate#box_id="] }.fetch(n.name, [])
      nar = n.receiver.is_a?(Prism::CallNode) && n.receiver.name == :box
      calls << Sigfactory::Parameters::Call.new(path: P, line: n.location.start_line, name: n.name.to_s, kind: "typed", receiver: nil, receiver_type: nar ? "::Box" : nil, reached: r, arguments: [], keywords: {}, spread: nil)
    end; n.compact_child_nodes.each(&walk) }
  walk.(Prism.parse(text).value)
  Sigfactory::ChangedReads.of({ P => text }, calls, Set["::Crate::_Record#box"], Set[], { "::Crate#box_id=" => Set["box_id", "box"] }).map(&:message)
end
{ "control: the change between" => "return unless box\nself.box_id = nil\nbox.open",
  "the change after a block that is kept" => "return unless box\nHOOKS << -> { box.open }\nself.box_id = nil",
  "the test calls a method of the box that changes the reader" => "return unless box && box&.detach\nbox.open",
  "a call on the box between, no safe navigation" => "return unless box\nbox.detach\nbox.open",
  "self handed on between" => "return unless box\nother.leave(self)\nbox.open" }.each { |n, b| puts "#{n.ljust(60)} #{ask.(b).inspect}" }
