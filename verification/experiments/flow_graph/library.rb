# frozen_string_literal: true

# Read library declarations as conditional normal results. No app signatures.
require "rbs"

class Library
  def initialize(paths)
    @methods = Hash.new { |h, k| h[k] = [] }
    @parents = {}
    @owners = Set.new
    paths.each do |path|
      Dir["#{path}/**/*.rbs"].sort.each do |file|
        next if file.include?("/_test/")
        visit(RBS::Parser.parse_signature(File.read(file))[2], "")
      end
    end
  end

  def visit(decls, prefix)
    decls.each do |decl|
      next unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module)
      owner = decl.name.absolute? ? decl.name.to_s : "#{prefix}::#{decl.name}"
      @owners << owner
      if decl.respond_to?(:super_class) && decl.super_class
        @parents[owner] = "::#{decl.super_class.name.to_s.delete_prefix('::')}"
      end
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |method|
        method.overloads.each do |overload|
          @methods[[owner, method.kind == :singleton, method.name]] << overload.method_type.type.return_type.to_s
        end
      end
      visit(decl.members, owner)
    end
  end

  # Resolve a short return name in its declaring namespace before falling
  # back to the root. In particular, URI::File and ::File are distinct.
  def qualified(owner, tag)
    return tag.delete_prefix("::") if tag.start_with?("::")
    scope = owner.split("::").drop(1)
    until scope.empty?
      name = (scope + [tag]).join("::")
      return name if @owners.include?("::#{name}")
      scope.pop
    end
    tag
  end

  def lookup(owner, singleton, name, parents)
    owner = { "::nil" => "::NilClass", "::true" => "::TrueClass", "::false" => "::FalseClass" }.fetch(owner, owner)
    return :receiver if owner == "::bool" && name == :nil?
    seen = Set.new
    while owner && seen.add?(owner)
      key = [owner, singleton, name]
      if @methods.key?(key)
        types = @methods[key].flat_map { _1.split(" | ") }.flat_map do |t|
          t.end_with?("?") ? [t.chop, "nil"] : [t]
        end.uniq
        return :void if types.include?("void")
        return :interface if types.any? { _1.match?(/\A(::)?_/) }
        return :opaque unless types.all? { _1.match?(/\A(bool|true|false|nil|(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*)\z/) &&
          !%w[Object BasicObject Class Module Array Hash Proc Set].include?(_1.delete_prefix("::")) }
        return [types.map { qualified(owner, _1) }, key]
      end
      owner = parents[owner] || (owner == "::Object" && !singleton ? "::Kernel" : @parents[owner]) || ("::Object" unless singleton)
    end
    :external
  end

  def self.for(root)
    paths = [RBS::EnvironmentLoader::DEFAULT_CORE_ROOT]
    lock = File.join(root, "Gemfile.lock")
    if File.file?(lock)
      File.read(lock).scan(/^    ([\w.-]+) \((\d[\d.]*)/) do |gem, version|
        next if gem.include?("..")
        [RBS::Repository::DEFAULT_STDLIB_ROOT, ENV.fetch("COLLECTION")].each do |base|
          match = Dir["#{base}/#{gem}/[0-9]*"].select { File.directory?(_1) && Gem::Version.correct?(File.basename(_1)) }
            .map { [Gem::Version.new(File.basename(_1)), _1] }.select { _1.first <= Gem::Version.new(version.sub(/\.$/, "")) }.max
          paths << match.last if match
        end
      end
    end
    new(paths.uniq)
  end
end
