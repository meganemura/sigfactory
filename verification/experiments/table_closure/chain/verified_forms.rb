# frozen_string_literal: true

require_relative "exit_forms"
require_relative "opaque_results"

module Chain
  # The checker nominates methods. Prove coverage on the explicit
  # form, then reconstruct the result on the ORIGINAL program.
  class VerifiedForms < OpaqueResults
    attr_reader :screen
    # Produce only in-memory texts. An edit must reparse both alone
    # and together with every other candidate in the file.
    def self.overlays(root,ids)
      scan = Source.new
      paths = {}.compare_by_identity
      Dir.glob("app/**/*.rb",base:root).sort.each do |path|
        next if path.include?("/vendor/")
        parsed = Prism.parse_file(File.join(root,path))
        raise "invalid source" unless parsed.success?
        scan.scan(parsed.value)
        ResponseRoute.nodes(parsed.value).grep(Prism::DefNode).each { |d| paths[d]=path }
      end
      planner = ExitForms.new
      edits = {"explicit"=>{},"joined"=>{}}
      scan.defs.each do |key,defs|
        next unless defs.one? && ids.include?(scan.method_id(key))
        body = defs.first
        next unless ResponseRoute.nodes(body).any? { |n| ExitForms::CONTROL.include?(n.type) }
        path = paths.fetch(body)
        text = File.read(File.join(root,path))
        edits.each do |mode,files|
          changes = planner.plan(body,mode.to_sym)
          next if changes.empty? || !ExitForms.edit(text,changes)
          (files[path] ||= []).concat(changes)
        end
      end
      edits.each_value do |files|
        files.each do |path,changes|
          files[path] = ExitForms.edit(File.read(File.join(root,path)),changes) || raise("combined parse failure")
        end
      end
      edits
    end


    def self.complete?(node)
      case node
      when Prism::ReturnNode then true
      when Prism::StatementsNode then complete?(node.body.last)
      when Prism::IfNode then complete?(node.statements) && complete?(node.subsequent)
      when Prism::UnlessNode then complete?(node.statements) && complete?(node.else_clause)
      when Prism::CaseNode then complete?(node.else_clause) && node.conditions.all? { |c| complete?(c.statements) }
      when Prism::ElseNode then complete?(node.statements)
      when Prism::BeginNode
        return false unless complete?(node.else_clause || node.statements)
        handler = node.rescue_clause
        while handler
          return false unless complete?(handler.statements)
          handler = handler.subsequent
        end
        true
      else false
      end
    end

    def self.usable?(types)
      types.is_a?(Array) && types.any? { |v| v!="bot" } && types.all? do |t|
        String===t && !t.empty? && !t.match?(/\b(?:untyped|void|top|Object|BasicObject|self|instance|class)\b/)
      end
    end

    def compare(control,explicit,joined,overlays)
      @screen = {}
      @changed = {}
      index = [control,explicit,joined].map do |rows|
        rows.group_by { |path,line,owner,sg,name,*_| ["m:#{owner}#{sg ? "." : "#"}#{name}",path,line] }
      end
      @targets.each do |id,hits|
        next unless hits.one?
        _,body,raw = hits.first
        path = raw.delete_prefix("/runbox/app/")
        line = body.location.start_line
        rows = index.map { |m| m.fetch([id,path,line],[]) }
        next unless rows.all?(&:one?)
        @changed[id] = [path,line,rows.map(&:first),overlays]
      end
      self
    end

    def eligible?(id)
      @current = id
      path,line,rows,overlays = @changed[id]
      return false unless path
      original = @targets.fetch(id).first[1]
      return false unless ResponseRoute.nodes(original).any? { |n| ExitForms::CONTROL.include?(n.type) }
      status = catch(:stop) do
        control,explicit,joined = rows
        throw :stop,:control if self.class.usable?([control[5],*control[6]])
        if joined!=control && self.class.usable?([joined[5],*joined[6]])
          throw :stop,:joined
        end
        throw :stop,:unknown unless self.class.usable?(explicit[6])
        text = overlays.fetch("explicit").fetch(path,nil)
        throw :stop,:unchanged unless text && explicit!=control
        parsed = Prism.parse(text)
        throw :stop,:parse unless parsed.success?
        defs = declarations(parsed.value).select { |k,d| method_id(k)==id && d.location.start_line==line }
        throw :stop,:definition unless defs.one?
        body = defs.first.last
        throw :stop,:fallthrough unless self.class.complete?(body.body)
        throw :stop,:count unless ResponseRoute.nodes(body).grep(Prism::ReturnNode).size==explicit[6].size
        :explicit
      end
      screen[id] = status
      %i[explicit joined].include?(status)
    end

    def invoke(host,eigen,node,depth)
      # A bottom annotation alone cannot discharge an exception arm.
      if !eigen && !node.receiver && !node.block && %i[raise fail].include?(node.name) &&
          lookup(host,false,node.name.to_s)==["Kernel",false,0]
        @needs << :nonreturning_kernel_raise
        return []
      end
      super
    end

    def proof(id)
      result = super
      @needs << :verified_form
      result
    end
  end
end
