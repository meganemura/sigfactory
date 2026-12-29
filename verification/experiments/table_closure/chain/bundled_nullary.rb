# frozen_string_literal: true

require_relative "bundled_bodies"
require_relative "nominal_arguments"
require_relative "../../../../lib/sigfactory/plain"

module Chain
  # A token has no argument vector. Require a single nullary definition
  # and a fixed normal return. Assumptions and member guards remain costs
  # outside A, so these edges are for sensitivity trials only.
  class BundledNullary < BundledBodies
    def check(token,scan,pins,withdrawn)
      (raw,eigen,name),arity = JSON.parse(token.delete_prefix("external:"))
      base = raw.delete_prefix("::")
      owner = base + (eigen ? "::<<self" : "")
      pairs = @index.fetch([owner,name],[]).select { |_,m| m.owner == owner && !m.answered_by }
      return :ambiguous unless pairs.one? && arity.nil?
      standing,m = pairs.first
      return :withdrawn unless standing.stands? && (standing.contract.assumed & withdrawn).empty?
      return :shape unless m.shape == "()" && !m.partial && !m.generator && !m.defined_by
      match = m.type.match(/\A\(\) -> (bool|(?:::[A-Z]\w*)+)\z/)
      return :result unless match
      actual,singleton,info = scan.lookup(base,eigen,name)
      return :dispatch unless actual == base && singleton == eigen && Array === info && info[2] == name
      path,line = info
      return :path unless String === path && path.end_with?("/#{m.path}")
      source = pins.pinned_source(path)
      return :pin unless Array === source
      root,file = source
      return :package unless file == File.join(root,m.path) &&
        (File.basename(root) == m.gem || File.basename(root).start_with?("#{m.gem}-") && File.basename(root).delete_prefix("#{m.gem}-").match?(/\A\d/))
      parsed = Prism.parse_file(file)
      return :parse unless parsed.success?
      defs = ResponseRoute.nodes(parsed.value).grep(Prism::DefNode).select do |d|
        d.location.start_line == line && d.name.to_s == name
      end
      return :parameters unless defs.one? && !defs.first.parameters
      [match[1],standing.contract.assumed]
    end

    def trial(extra,scan,pins,project)
      config = File.join(project,"config/sigfactory.rb")
      withdrawn = File.file?(config) ? Sigfactory::Plain.withdrawn(File.read(config)).map(&:last) : []
      classify(extra).select { |_,s| s == :direct }.keys.to_h do |token|
        [token,check(token,scan,pins,withdrawn)]
      end
    end
  end
end
