# frozen_string_literal: true

require_relative "challenge"

module Chain
  class ViewInputs < Challenge
    def self.parse_view(text)
      # A deliberately narrow extractor. Reject unsupported ERB boundaries.
      return if text.include?("<%%") || text.include?("%%>")
      chunks = []
      rest = text.gsub(/<%([-=#]?)(.*?)\-?%>/m) do
        chunks << Regexp.last_match(2) unless Regexp.last_match(1) == "#"
        ""
      end
      return if rest.include?("<%") || rest.include?("%>")
      tree = Prism.parse(chunks.join("\n"))
      tree.value if tree.success?
    end

    def inspect_views(root, expected)
      index = calls_for(expected.keys)
      results = Hash.new(0)
      fields = Hash.new { |h, k| h[k] = [] }
      Dir.glob(File.join(root, "app/views/**/*.erb")).each do |file|
        text = File.read(file, encoding: "UTF-8")
        next unless index.values.flatten(1).any? { |row| ViewInputs.pattern(row.first).match?(text) }
        results[:files] += 1
        tree = ViewInputs.parse_view(text)
        unless tree
          results[:parse_failed] += 1
          next
        end
        nodes = ResponseRoute.nodes(tree)
        writes = nodes.filter_map do |n|
          n.name if n.class.name.start_with?("Prism::InstanceVariable") && !n.is_a?(Prism::InstanceVariableReadNode)
        end
        nodes.grep(Prism::CallNode).each do |call|
          next unless index.key?(call.name)
          index[call.name].each do |key, params, name, id|
            next if call.name == :new && call.receiver&.slice&.split("::")&.last != key.first.split("::").last
            matched = Binding.match(params, call)
            expr = matched.fetch(name).last if matched.is_a?(Hash)
            sources = expected.fetch(id).map { _1.split("@", 2).last }.uniq
            result = if !expr.is_a?(Prism::InstanceVariableReadNode)
                       :other
                     elsif writes.include?(expr.name)
                       :written
                     elsif sources == [expr.name.to_s.delete_prefix("@")]
                       :same_name
                     else
                       :different
                     end
            fields[id] << result
            results[result] += 1
          end
        end
      end
      results.merge(targets: fields.size, matching: fields.count { |_, v| v.uniq == [:same_name] })
    end

    def view_report(tree, root, modules, slots = @slots)
      challenge(tree, root, modules, slots) do |_, hits, expected|
        p inspect_views(root, expected).merge(mentions: hits.values.sum)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::ViewInputs.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  scan.index_files(root, project)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  scan.converge(modules)
  scan.view_report(tree, root, modules)
end
