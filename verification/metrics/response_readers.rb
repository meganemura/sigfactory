# frozen_string_literal: true

require "rbs"
require "tmpdir"
require "open3"

# Isolate the generated reader pairs and vary only intersection order.
decls = RBS::Parser.parse_signature(File.read(ARGV.fetch(0))).last
record, overlay = %w[::Message ::Message::_Unsaved].map do |name|
  matches = decls.select { |d| d.respond_to?(:name) && d.name.to_s == name }
  raise "ambiguous declaration" unless matches.one?
  matches.first.members.grep(RBS::AST::Members::MethodDefinition).group_by(&:name)
end
pairs = overlay.filter_map do |name, defs|
  next unless defs.one? && defs.first.overloads.one?
  fn = defs.first.overloads.first.method_type
  next unless fn.to_s.start_with?("() -> ") && fn.type.return_type.is_a?(RBS::Types::Optional)
  base = record.fetch(name)
  raise "unexpected reader" unless base.one? && base.first.overloads.one? &&
    base.first.overloads.first.method_type.to_s == "() -> #{fn.type.return_type.type}"
  [name, base.first.location.source, defs.first.location.source, fn.type.return_type.type.to_s]
end
raise "no readers" if pairs.empty?
save = record.fetch(:save).fetch(0).location.source
Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile", "target :probe do\n  signature 'probe.rbs'\n  check 'probe.rb'\nend\n")
  %w[::Message ::Message::_Unsaved].permutation.each do |order|
    methods = []
    signatures = []
    pairs.each do |name, _, _, result|
      ["", "@new_message.save; "].each_with_index do |prefix, i|
        key = "check_#{name}_#{i}"
        methods << "  def #{key}; #{prefix}@new_message.#{name}; end"
        signatures << "  def #{key}: () -> #{result}"
      end
    end
    File.write("#{dir}/probe.rb", ["class Probe", *methods, "end"].join("\n"))
    File.write("#{dir}/probe.rbs", <<~RBS)
      class User
      end
      class Message
        #{save}
        #{pairs.map { _1[1] }.join("\n")}
      end
      interface Message::_Unsaved
        #{pairs.map { _1[2] }.join("\n")}
      end
      class Probe
        @new_message: (#{order.join(" & ")})
        #{signatures.join("\n")}
      end
    RBS
    %w[steep scarp].each do |tool|
      out, err, status = Open3.capture3(tool, "check", chdir: dir)
      raise err unless [0, 1].include?(status.exitstatus)
      expected = order.first == "::Message" ? (2..methods.size + 1).to_a : []
      actual = out.scan(/^probe\.rb:(\d+):\d+: \[error\]/).flatten.map(&:to_i).sort
      raise "unexpected diagnostics" unless actual == expected &&
        out.scan("Diagnostic ID: Ruby::MethodBodyTypeMismatch").size == expected.size &&
        status.exitstatus == (expected.empty? ? 0 : 1)
      puts "#{tool} #{order.join(' & ')}: #{actual.size}/#{methods.size} non-null claims rejected"
    end
  end
end
