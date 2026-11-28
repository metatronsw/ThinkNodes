# ThinkNodes jegyzet ##

Ez egy **félkövér**, egy *dőlt*, egy _aláhúzásos_ és egy ~~áthúzott~~ szó; a szó_belseji_aláhúzás nem kiemelés.
Kód a sorban: `let a = 1`, kettős: ``a ` b``, és egy \*védett\* csillag.

## Listák

- első elem [linkkel](https://example.com/a(b) "cím")
* második ![kép](kep.png)
+ harmadik <https://thinknodes.hu> és <info@example.com>
1. számozott
2) másik
- [ ] nyitott feladat
- [x] kész feladat

> Idézet **kiemeléssel**
> > beágyazott idézet

Setext címsor
=============

---
* * *

| Oszlop | Érték |
|:-------|------:|
| a      | 1     |

Csupasz cím: https://example.com/x?y=1. Hivatkozás: [ref][r] és <b>HTML</b> <!-- megjegyzés -->

[r]: https://example.com/ref "Cím"

```swift
struct A { let n = 1_000 } // megjegyzés
```

```json
{"a": [true, null]}
```

~~~
nyers *szöveg* `kód nélkül`
~~~

```ismeretlen
<b>nem színezett</b>
```

```
lezáratlan kódblokk
