# Modules that an initializer prepends to a gem's class

`forms.rb` holds initializers, each beside a small module prepended to
`ActionView::Template`, with 1 where `redirect_to` then returns and does not
end the request. The names counted as replaced must hold it there, and must
be empty in the others.
