require 'prism'
module ViewGuard
  # A prefilter only. A second type check must preserve every call and ancestor.
  SHAPES = %i[def_node parameters_node required_parameter_node statements_node
    if_node else_node unless_node call_node arguments_node local_variable_read_node return_node
    string_node array_node block_argument_node keyword_hash_node symbol_node assoc_node
    constant_read_node true_node false_node nil_node integer_node].freeze
  DYNAMIC = %i[eval instance_eval class_eval module_eval send __send__ public_send
    method public_method binding define_method define_singleton_method
    instance_variable_get instance_variable_set].freeze
  def self.check(text, name, hosts, &lookup)
    tree=Prism.parse(text)
    return :syntax unless tree.success?
    body=tree.value.statements.body
    mod=body.first
    return :namespace unless body.one? && Prism::ModuleNode===mod && mod.constant_path.slice==name
    defs=mod.body&.body || []
    return :declarations if defs.empty? || !defs.all?{|d|Prism::DefNode===d && !d.receiver} || defs.map(&:name).uniq.size!=defs.size
    return :host if hosts.empty?
    required=[]
    defs.each do |d|
      nodes=[d]
      nodes.each do |n|
        return :shape unless SHAPES.include?(n.type)
        nodes.concat(n.compact_child_nodes)
        next unless Prism::CallNode===n
        return :dynamic if DYNAMIC.include?(n.name)
        next if n.receiver
        return :shadow if defs.any?{|z|z.name==n.name}
        decl=lookup.call(n)
        return :unresolved unless decl&.start_with?("::ActionView::Helpers::") && decl.end_with?("##{n.name}")
        records=hosts.map{|h|h.call(n.name)}
        return :dispatch unless records.uniq.length == 1 && records.first && records.first.first==decl
        required<<decl
      end
    end
    required.empty? ? :unused : :candidate
  end
end
