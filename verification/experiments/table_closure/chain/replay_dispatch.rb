# frozen_string_literal: true

require_relative "nominal_seeds"
require "rbs"

module Chain
  # Discharge only dispatch. The returned value still has to come from
  # the two rechecks. Generated declarations are product premises.
  class ReplayDispatch < NominalSeeds
    def signatures(root)
      result = {}
      Dir.glob(File.join(root,"sig/sigfactory/**/*.rbs")).sort.each do |file|
        RBS::Parser.parse_signature(File.read(file)).last.each do |decl|
          next unless RBS::AST::Declarations::Class === decl || RBS::AST::Declarations::Module === decl
          next unless decl.name.to_s.start_with?("::")
          decl.members.each do |member|
            next unless RBS::AST::Members::MethodDefinition === member && member.instance?
            key = [decl.name.to_s.delete_prefix("::"),member.name.to_s]
            if result.key?(key) || member.overloading? || !member.overloads.one?
              result[key] = nil
              next
            end
            method = member.overloads.first.method_type
            next unless method.type_params.empty? && method.type.required_positionals.empty? &&
              method.type.required_keywords.empty? && !method.block&.required
            result[key] = method.type.return_type.to_s
          end
        end
      end
      result
    end

    def stable(roots)
      first,*rest = roots.map { |root| signatures(root) }
      @stable = first.select { |key,type| type && rest.all? { |h| h[key] == type } }
      self
    end

    def classes(type)
      case type
      when RBS::Types::Union then type.types.flat_map { |arm| classes(arm) }
      when RBS::Types::Optional then classes(type.type) + ["NilClass"]
      when RBS::Types::Bases::Bool then %w[TrueClass FalseClass]
      when RBS::Types::Bases::Nil then ["NilClass"]
      when RBS::Types::ClassInstance
        name = type.name.to_s
        throw :unverified unless name.start_with?("::") && type.args.empty? && Graph.exact?(name)
        [name.delete_prefix("::")]
      else throw :unverified
      end
    end

    def receivers(call,owner,argument)
      recv = call.receiver
      names = case recv
      when nil, Prism::SelfNode then [owner]
      when Prism::LocalVariableReadNode then classes(RBS::Parser.parse_type(argument))
      when Prism::CallNode
        throw :unverified if recv.arguments || recv.block
        answers = receivers(recv,owner,argument).flat_map do |name|
          entry = lookup(name,false,recv.name.to_s)
          throw :unverified unless entry
          type = @stable[[name,recv.name.to_s]] || @stable[[entry.first,recv.name.to_s]]
          throw :unverified unless type
          classes(RBS::Parser.parse_type(type))
        end
        answers << "NilClass" if recv.safe_navigation?
        answers
      else throw :unverified
      end
      names = names - ["NilClass"] if call.safe_navigation?
      throw :unverified if names.empty?
      names.uniq
    end

    def covered?(call,owner,argument)
      catch(:unverified) do
        return receivers(call,owner.delete_prefix("::"),argument).all? do |name|
          entry = lookup(name,false,call.name.to_s)
          entry && (!entry.last.is_a?(Array) || entry.last[2] == call.name.to_s)
        end
      end
      false
    end
  end
end
