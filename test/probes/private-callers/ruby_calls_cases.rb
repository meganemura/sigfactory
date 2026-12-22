# [name, source, run-time expression, target]: the type written for the target must hold the value.
# Ruby's own C code calls some methods by name on an object it is handed, and
# such a call reaches a private method. $seen holds what the last call passed.
CASES = [
  ["PR0 coerce", "class Cart\n  def show = coerce(\"a\")\n  private def coerce(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (1 + c rescue 0); $seen", "Cart#coerce"],
  ["PR1 marshal_load", "class Cart\n  def show = marshal_load(\"a\")\n  private def marshal_load(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (Marshal.load(Marshal.dump(Cart.new).sub('o:', 'U:').sub(/i?\\x00\\z/, 'i\\x0a')) rescue 0); $seen", "Cart#marshal_load"],
  ["PR2 _dump", "class Cart\n  def show = _dump(\"a\")\n  private def _dump(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (Marshal.dump(c) rescue 0); $seen", "Cart#_dump"],
  ["PR3 to_str", "class Cart\n  def show = to_str(\"a\")\n  private def to_str(text = 1)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; ('a' + c rescue 0); $seen", "Cart#to_str"],
  ["PR4 exception", "class Cart\n  def show = exception(\"a\")\n  private def exception(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (raise(c, 5) rescue 0); $seen", "Cart#exception"],
  ["PR5 each", "class Cart\n  def show = each(\"a\")\n  private def each(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (Enumerator.new(3){}.size; c.to_enum(:each, 5).to_a rescue 0); $seen", "Cart#each"],
  ["PR6 call", "class Cart\n  def show = call(\"a\")\n  private def call(text)\n    $seen = text\n    text\n  end\nend\n", "c = Cart.new; c.show; (trap(:USR1, c); Process.kill(:USR1, $$); sleep 0.1 rescue 0); $seen", "Cart#call"],
  ["PR7 ===", "class Cart\n  def show = self.===(\"a\")\n  def title = @title\n  private def ===(text)\n    @title = text\n    true\n  end\nend\n", "c = Cart.new; c.show; (case 5 when c then 1 end); c.title", "Cart#title"]
].freeze
