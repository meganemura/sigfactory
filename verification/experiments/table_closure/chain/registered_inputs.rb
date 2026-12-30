# frozen_string_literal: true

require_relative "framework_inputs"

module Chain
  class RegisteredInputs < FrameworkInputs
    attr_reader :trace

    def index(root,pins)
      super
      @trace = {}
      @registrations = Hash.new { |h,k| h[k]=[] }
      Dir.glob("app/**/*.rb",base:root).each do |path|
        register(Prism.parse_file(File.join(root,path)).value,"")
      end
      self
    end

    def register(node,scope)
      case node
      when Prism::ProgramNode,Prism::StatementsNode
        node.compact_child_nodes.each { |n| register(n,scope) }
      when Prism::ClassNode,Prism::ModuleNode
        name = node.constant_path.slice
        return unless name.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        return if !scope.empty? && name.include?("::") && !name.start_with?("::")
        register(node.body,name.start_with?("::") ? name : "#{scope}::#{name}")
      when Prism::CallNode
        return if scope.empty? || node.block || (node.receiver && !node.receiver.is_a?(Prism::SelfNode))
        args = node.arguments&.arguments || []
        case node.name
        when :before_action,:after_action,:prepend_before_action,:append_before_action,
             :before_validation,:after_validation,:before_save,:after_save,:before_create,:after_create,
             :before_update,:after_update,:before_destroy,:after_destroy,:after_commit,:validate
          args.grep(Prism::SymbolNode).each { |s| @registrations[[scope,s.unescaped]] << [node,[]] }
        when :rescue_from
          return unless Prism::KeywordHashNode===args.last && args.size>1
          pairs = args.last.elements
          return unless pairs.one? && Prism::AssocNode===pairs.first && Prism::SymbolNode===pairs.first.key &&
            pairs.first.key.unescaped=="with" && Prism::SymbolNode===pairs.first.value
          @registrations[[scope,pairs.first.value.unescaped]] << [node,args[0...-1]]
        end
      end
    end

    def contract(host,call,exceptions)
      owner,side,info = lookup(host,true,call.name.to_s)
      throw :stop,:macro unless Array===info && info[2]==call.name.to_s && !side
      pin = @pins.pinned_source(info.first)
      throw :stop,:unreadable unless Array===pin
      expected = case call.name
                 when :rescue_from then ["ActiveSupport::Rescuable::ClassMethods","active_support/rescuable.rb"]
                 when :validate then ["ActiveModel::Validations::ClassMethods","active_model/validations.rb"]
                 else
                   if call.name.to_s.end_with?("_action")
                     ["AbstractController::Callbacks::ClassMethods","abstract_controller/callbacks.rb"]
                   else
                     ["ActiveRecord::Callbacks::ClassMethods","active_record/callbacks.rb"]
                   end
                 end
      throw :stop,:implementation unless owner==expected.first && pin.last.end_with?("/lib/#{expected.last}")
      return [] if exceptions.empty?
      exceptions.map do |expr|
        type = expr.slice
        throw :stop,:matcher unless lookup(type.delete_prefix("::"),true,"===")==["Module",false,0]
        throw :stop,:exception unless type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/) &&
          @constants.include?(type.delete_prefix("::")) && ancestors(type.delete_prefix("::"),false).include?("Exception")
        type
      end
    end

    def prove(id)
      key,body,param,path = @entries.fetch(id) { throw :stop,:scope }
      owner,eigen,msg = key
      host = owner.delete_prefix("::")
      log = @trace[id] = []
      log << :mention if @mentions.include?(msg)
      regs = @registrations[[owner,msg]]
      log << :registered unless regs.empty?
      if msg=="perform" && ancestors(host,false).include?("ActiveJob::Base")
        log << :job
        throw :stop,:job_definition unless !eigen && defs[key].one? && lookup(host,false,msg)==[host,false,[path,body.location.start_line,msg]]
        dispatch = lookup(host,false,"perform_now")
        log << :wrapped unless dispatch&.first=="ActiveJob::Execution"
        pending = @calls["perform_later"].select { |c| c.receiver&.slice&.delete_prefix("::")==host }
        log << :enqueue unless pending.empty?
        throw :stop,:serialized_input unless pending.empty?
        throw :stop,:no_job_site
      end
      if regs.empty?
        throw :stop,:no_registration if msg=="initialize" || eigen
        log << :implicit
        throw :stop,:other_call if @extra.any? { |s| s.node.name.to_s==msg }
        return super
      end
      throw :stop,:singleton if eigen
      throw :stop,:definition unless defs[key].one? && lookup(host,false,msg)==[host,false,[path,body.location.start_line,msg]]
      throw :stop,:host unless @modules.dig(host,"class")
      values = regs.flat_map do |call,exceptions|
        args = contract(host,call,exceptions)
        log << :contract
        ps = body.parameters
        if args.empty?
          throw :stop,:shape unless ps.requireds.empty? && ps.posts.empty? &&
            ps.keywords.none? { |p| Prism::RequiredKeywordParameterNode===p }
          throw :stop,:default unless param.respond_to?(:value) && LITERALS.key?(param.value.type)
          [LITERALS.fetch(param.value.type)]
        else
          throw :stop,:shape unless ps.compact_child_nodes==[param] && Prism::RequiredParameterNode===param
          args
        end
      end
      throw :stop,:other_call unless @calls[msg].empty? && @extra.none? { |s| s.node.name.to_s==msg }
      values.uniq
    end

    def apply(model,extra=[])
      @extra = extra
      view = model.dup
      view.instance_variable_set(:@targets,model.targets.select do |id|
        model.graph.rows.fetch(id,[]).any? { |e| %i[parameter_shape no_visible_call].include?(e.stop) }
      end)
      copy = super(view)
      copy.instance_variable_set(:@targets,model.targets)
      copy
    end
  end
end
