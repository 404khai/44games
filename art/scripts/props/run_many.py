import sys, os, traceback
sys.dont_write_bytecode = True
D = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, D)
for name in sys.argv[1:]:
    p = os.path.join(D, name)
    print("=== %s ===" % name)
    try:
        exec(compile(open(p).read(), p, "exec"), {"__name__": "__main__", "__file__": p})
        print("--- %s OK" % name)
    except Exception:
        print("--- %s FAILED\n%s" % (name, traceback.format_exc()[-2500:]))
