# Why parameterize stays untyped

Decision: drop the general return type. Research commits 53153b82 and
46195970 on 23bef828 must not be integrated. The returned value is the
object produced by duplication or transliteration. Ruby permits both
to return a non-string object responding to the subsequent mutations.

Three archive observations and eight Shop assertions passed, including
withdrawal on a visible singleton dup and a replaced inflector. Those
tests miss a supported I18n configuration route. A translation rule
registered with store_translations can be a Proc. Give it an object
implementing encoding and gsub!, then use an empty separator and preserve
case. The object itself is returned. The executable examples are in
test/probes/parameterize at 46195970.

Verify also registered the Proc, used it, then replaced it with a Hash.
The current locale data showed the Hash but the backend reused the
cached Proc translator. A boot-time check of the current rule would
therefore be insufficient. A general contract would need evidence about
effective cached translators, custom backends and subsequent writes.
Seven syntactic uses in app/lib across the four targets (five Writebook,
two Lobsters) do not justify that complexity. A future narrower rule
would need to establish the actual duplication path and input encoding.

In the local Writebook SQLite test boot without collection, body inference
enabled, the actual generated return stayed untyped. Forcing only this
RBS return to String in a temporary copy increased Scarp typed calls
from 2,366 to 2,367 of 3,322 across 117 app/lib files with no diagnostic
delta. That one call is a hypothetical isolated benefit. Shipped gain: zero.

At 46195970, bin/probe --base 23bef828 test/probes/parameterize
reported two new holes in six rows. Both Steep and Scarp accepted String
for the custom locale case where the runtime object was SlugProbe.
The earlier four rows alone were clean. Keep this failing research
revision as evidence and leave the default signature unchanged.
