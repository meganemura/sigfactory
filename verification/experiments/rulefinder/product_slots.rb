# frozen_string_literal: true

require "rbs"
require "rubygems/package"
require "zlib"
require "json"
require "set"

class ProductSlots
  attr_reader :typed
  def initialize
    @typed = Set.new
    @unknown = Set.new
  end

  def record(key, type)
    (type.is_a?(RBS::Types::Bases::Any) ? @unknown : @typed) << key
  end

  def scan(decl, scope = nil)
    return unless decl.respond_to?(:members) && decl.respond_to?(:name)
    name = decl.name.to_s
    owner = name.start_with?("::") ? name.delete_prefix("::") : [scope, name].compact.join("::")
    decl.members.each do |member|
      case member
      when RBS::AST::Members::MethodDefinition
        method = (member.kind == :singleton ? "self." : "") + member.name.to_s
        member.overloads.each do |overload|
          fn = overload.method_type.type
          record([:r, owner, method], fn.return_type)
          next unless fn.is_a?(RBS::Types::Function)
          (fn.required_positionals + fn.optional_positionals + fn.trailing_positionals).each do |p|
            record([:p, owner, method, p.name.to_s], p.type) if p.name
          end
          fn.required_keywords.merge(fn.optional_keywords).each do |k, p|
            record([:p, owner, method, k.to_s], p.type)
          end
        end
      when RBS::AST::Members::InstanceVariable
        record([:f, owner, member.name.to_s], member.type)
      else
        scan(member, owner)
      end
    end
  end

  def load_zip(path)
    %w[default full].each do |mode|
      IO.popen(["unzip", "-p", path, "#{mode}/sig-sigfactory.tar.gz"], "rb") do |io|
        gz = Zlib::GzipReader.new(io)
        Gem::Package::TarReader.new(gz) do |tar|
          tar.each do |entry|
            next unless entry.file? && entry.full_name.end_with?(".rbs")
            RBS::Parser.parse_signature(entry.read.force_encoding("UTF-8")).last.each { scan(_1) }
          end
        end
        gz.read
      end
      raise unless $?.success?
    end
    @unknown - @typed
  end
end
