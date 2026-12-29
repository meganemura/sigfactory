require "prism"
module SourceGuard
  # For simple top-level helpers with explicit top-level test classes only.
  def self.check(sources, name, hosts)
    return :scope unless [name,*hosts].all?{|n|n.match?(/\A[A-Z]\w*\z/)} && !hosts.empty?
    declarations=Hash.new(0)
    includes=[]
    sources.each do |path,text|
      program=Prism.parse(text)
      return :syntax unless program.success?
      top=program.value.statements.body
      allowed=[]
      top.each do |node|
        if Prism::ModuleNode===node && node.constant_path.slice==name
          declarations[name]+=1
          allowed<<node.constant_path
        elsif Prism::ClassNode===node && hosts.include?(node.constant_path.slice)
          host=node.constant_path.slice
          return :parent unless node.superclass&.slice&.delete_prefix('::')=='ActionView::TestCase'
          declarations[host]+=1
          allowed<<node.constant_path
          node.body&.body&.each do |call|
            next unless Prism::CallNode===call && call.name==:include && !call.receiver && !call.block
            args=call.arguments&.arguments || []
            next unless args.length==1 && args.first.slice==name
            includes<<host
            allowed<<args.first
          end
        end
      end
      queue=[program.value]
      queue.each do |n|
        queue.concat(n.compact_child_nodes)
        next if allowed.include?(n)
        if n.type.to_s.start_with?('constant') && n.respond_to?(:name) && [name,*hosts].include?(n.name.to_s)
          return :other_reference
        end
        if (Prism::StringNode===n||Prism::SymbolNode===n)&&[name,*hosts].any?{|k|n.unescaped.b.match?(/\b#{Regexp.escape(k.b)}\b/n)}
          return :literal
        end
      end
    end
    return :definitions unless [name,*hosts].all?{|n|declarations[n]==1}
    includes.sort==hosts.sort ? :candidate : :includes
  end
end
