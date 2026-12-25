# cython: language_level=3

# The contents of this file are subject to the BitTorrent Open Source License
# Version 1.1 (the License).  You may not copy or use this file, in either
# source code or executable form, except in compliance with the License.  You
# may obtain a copy of the License at http://www.bittorrent.com/license/.
#
# Software distributed under the License is distributed on an AS IS basis,
# WITHOUT WARRANTY OF ANY KIND, either express or implied.  See the License
# for the specific language governing rights and limitations under the
# License.

# Based on https://github.com/karamanolev/bencode3/blob/master/bencode.py



END_CHAR = ord('e')
ARRAY_TYPECODE = 'b'

class BTFailure(Exception):
    pass


def decode_int(bytes x, int f):
    f += 1
    cdef long new_f = x.index(b'e', f)
    cdef bytes raw = x[f:new_f]
    digits = raw[1:] if raw[0] == b'-'[0] else raw
    if not digits.isdigit():
        # int() would also accept '+', '_' and whitespace
        raise ValueError()
    n = int(raw)
    if x[f] == b'-'[0]:
        if x[f + 1] == b'0'[0]:
            raise ValueError()
    elif x[f] == b'0'[0] and new_f != f + 1:
        raise ValueError()
    return n, new_f + 1


def decode_string(bytes x, int f):
    cdef long colon = x.index(b':', f)
    cdef bytes digits = x[f:colon]
    if not digits.isdigit():
        raise ValueError()
    cdef long n = int(digits)
    if x[f] == b'0'[0] and colon != f + 1:
        raise ValueError()
    colon += 1
    return x[colon:colon + n], colon + n


def decode_list(bytes x, int f):
    r, f = [], f + 1
    while x[f] != END_CHAR:
        v, f = decode_func[x[f]](x, f)
        r.append(v)
    return r, f + 1


def decode_dict(bytes x, int f):
    r = {}
    f += 1
    while x[f] != END_CHAR:
        k, f = decode_string(x, f)
        r[k], f = decode_func[x[f]](x, f)
    return r, f + 1


decode_func = dict()

for func, keys in [
    (decode_list, 'l'),
    (decode_dict, 'd'),
    (decode_int, 'i'),
    (decode_string, [str(x) for x in range(10)])
]:
    for key in keys:
        decode_func[ord(key)] = func


def bdecode2(bytes x):
    try:
        r, l = decode_func[x[0]](x, 0)
    except (IndexError, KeyError, ValueError):
        raise BTFailure("not a valid bencoded string")
    return r, l

def bdecode(bytes x):
    r, l = bdecode2(x)
    if l != len(x):
        raise BTFailure("invalid bencoded value (data after valid prefix)")
    return r

cdef encode(v, list r):
    tp = type(v)
    if tp in encode_func:
        return encode_func[tp](v, r)
    else:
        for tp, func in encode_func.items():
            if isinstance(v, tp):
                return func(v, r)
    raise BTFailure(
        "Can't encode {0}(Type: {1})".format(v, type(v))
    )


cdef encode_int(long x, list r):
    r.append(b'i')
    r.append(str(x).encode())
    r.append(b'e')


cdef encode_long(x, list r):
    r.append(b'i')
    r.append(str(x).encode())
    r.append(b'e')


cdef encode_bytes(x, list r):
    r.append(b'%d:' % len(x))
    r.append(x)


cdef encode_string(str x, list r):
    cdef bytes raw = x.encode()
    r.append(b'%d:' % len(raw))
    r.append(raw)


cdef encode_list(x, list r):
    r.append(b'l')
    for i in x:
        encode(i, r)
    r.append(b'e')


cdef encode_dict(x, list r):
    r.append(b'd')
    item_list = list(x.items())
    try:
        item_list.sort()
    except TypeError:
        # str and bytes can't be compared, so sort all keys as bytes
        items = {k.encode() if isinstance(k, str) else k: v for k, v in item_list}
        if len(items) != len(item_list):
            raise BTFailure("Can't encode a dict with the same key as str and bytes")
        item_list = sorted(items.items())
    for k, v in item_list:
        if isinstance(k, str):
            k = k.encode()
        encode_bytes(k, r)
        encode(v, r)
    r.append(b'e')


encode_func = {
    int: encode_long,
    bool: encode_int,
    bytes: encode_bytes,
    str: encode_string,
    list: encode_list,
    tuple: encode_list,
    dict: encode_dict,
}


def bencode(x):
    r = []
    encode(x, r)
    return b''.join(r)
