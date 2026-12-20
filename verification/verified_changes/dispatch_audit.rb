# frozen_string_literal: true

require_relative "discover"

module VerifiedChanges
  module DispatchAudit
    module_function

    Unsupported = SourceLookup::Unsupported
    TARGETS = { :title= => :punctuationEnd, username_regex_s: :regexpWrapper,
                username_regex_html: :regexpWrapper }.freeze
    MODELS = %w[Lookup Incremental Dispatch Substitution Owned OwnedDispatch].freeze

    def probe(ruby, version)
      out, error, ok = Open3.capture3({ "RUBYOPT" => nil, "RUBYLIB" => nil, "BUNDLE_GEMFILE" => nil },
                                     ruby, "--disable-gems", File.join(__dir__, "core_probe.rb"))
      raise Unsupported, error unless ok.success?
      actual, title, regexp = out.lines.map(&:strip)
      raise Unsupported, "Ruby version mismatch" unless actual == version
      { punctuationEnd: title.split, regexpWrapper: [regexp.split.first, *regexp.split] }
    end

    def chains(slots)
      raise Unsupported, "expected four lookups" unless slots.size == 4
      fields = slots.map do |chain|
        ids = chain.split(",").map { Integer(_1, 10) }
        steps = ids.map { |id| id.zero? ? ".miss" : id.negative? ? ".blocked" : ".body #{id}" }
        "⟨[#{steps.join(', ')}], #{steps.size - 1}⟩"
      end
      "⟨#{fields.join(', ')}⟩"
    end

    def check(traces)
      terms = TARGETS.values.each_with_index.map do |pat, i|
        <<~LEAN
          def reference#{i} : Calls := #{chains(traces.fetch(pat))}
          theorem accepts#{i} : valid reference#{i} .#{pat} = true := by decide
          def replay#{i} := checked accepts#{i}
          #print axioms replay#{i}
          def site#{i} (actual : Calls) (same : unchanged reference#{i} actual = true) :=
            checked (guarded accepts#{i} actual same)
          #print axioms site#{i}
        LEAN
      end
      Constructor.verify("import OwnedDispatch\nopen OwnedDispatch\n" + terms.join, models: MODELS)
    end

    def audit_source(root)
      constants = []
      owners = {}
      positions = {}
      files = Dir.glob("{app,lib,config}/**/*.rb", base: root).sort
      files.each do |path|
        tree = Prism.parse_file(File.join(root, path))
        raise Unsupported, "parse failure" unless tree.success?
        GeneratedConstructors.walk(tree.value) do |node, parents|
          if node.is_a?(Prism::ConstantReadNode) && %i[String Regexp].include?(node.name) &&
             (parents.last.is_a?(Prism::SingletonClassNode) || parents.last.is_a?(Prism::DefNode))
            raise Unsupported, "core singleton reopening"
          end
          case node
          when Prism::ClassNode, Prism::ModuleNode
            name = GeneratedConstructors.owner(parents + [node])
            raise Unsupported, "core reopening" if %w[String Regexp].include?(name)
            next unless %w[Username UsernameAttribute Story].include?(name)
            raise Unsupported, "ambiguous owner" if owners.key?(name) || parents.size != 2
            owners[name] = node
          when Prism::ConstantWriteNode
            constants << [parents[-2], node.value] if node.name == :VALID_USERNAME
          when Prism::CallNode
            if %i[using refine class_eval module_eval define_method define_singleton_method const_set remove_const].include?(node.name) ||
               %w[String Regexp].include?(node.receiver&.slice&.delete_prefix("::"))
              raise Unsupported, "unreviewed dispatch change in #{path}" unless %i[new escape union regexp quote try_convert].include?(node.name)
            end
          end
        end
      end
      owner, value = constants.first
      unless constants.one? && owner.equal?(owners.fetch("UsernameAttribute")) &&
             value.is_a?(Prism::RegularExpressionNode) &&
             owners.fetch("Username").body.body.grep(Prism::CallNode)
               .select { %i[include prepend].include?(_1.name) }.map(&:slice) == ["include UsernameAttribute"]
        raise Unsupported, "unreviewed constant"
      end
      TARGETS.each do |name, pat|
        title = pat == :punctuationEnd
        methods = owners.fetch(title ? "Story" : "Username").body.body.grep(Prism::DefNode).select { _1.name == name }
        m = methods.first
        unless methods.one? && (title ? !m.receiver && m.parameters&.slice == "t" : m.receiver.is_a?(Prism::SelfNode))
          raise Unsupported, "method shape changed"
        end
        positions[name] = []
        GeneratedConstructors.walk(m.body) do |call, _|
          next unless call.is_a?(Prism::CallNode) && call.name == :gsub
          producer = call.receiver
          next unless producer.is_a?(Prism::CallNode)
          if title
            conversion = producer.receiver
            next unless producer.slice == "t.to_s.strip" && conversion.is_a?(Prism::CallNode) &&
                        conversion.receiver.is_a?(Prism::LocalVariableReadNode)
          else
            next unless producer.slice == "VALID_USERNAME.to_s" && producer.receiver.is_a?(Prism::ConstantReadNode)
          end
          positions[name] << call.message_loc.end_offset
        end
        raise Unsupported, "unexpected receiver" unless positions[name].one?
      end
      [files.length, positions]
    end

    def report(root, ruby)
      version = File.read(File.join(root, ".ruby-version")).strip
      files, positions = audit_source(root)
      rows = VerifiedChanges.discover(root, GsubBang)[:candidates]
      sites = TARGETS.map do |name, pat|
        title = pat == :punctuationEnd
        file = title ? "app/models/story.rb" : "app/models/username.rb"
        candidates = rows.select { _1[:file] == file && _1[:method] == name && _1[:match] == pat }
        raise Unsupported, "missing site #{name}" unless candidates.one?
        row = candidates.first
        unless positions.fetch(name).first == row[:edit][:byte_offset] &&
               (title || row.dig(:dependency, :constant) == "UsernameAttribute::VALID_USERNAME")
          raise Unsupported, "changed receiver"
        end
        { method: name, file: file, line: row[:line], producer: row[:assumes],
          receiver: title ? :requires_plain_string_input : :regexp_literal_via_include }
      end
      traces = probe(ruby, version)
      check(traces)
      { ruby: version, scanned_files: files, source: :static, trace: :isolated_core,
        reference_prefixes: traces,
        condition: "same lookup prefixes as the clean runtime, ordinary constant lookup and core contracts",
        sites: sites }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby dispatch_audit.rb APP MATCHING_RUBY" unless ARGV.length == 2
  puts JSON.pretty_generate(VerifiedChanges::DispatchAudit.report(*ARGV))
end
