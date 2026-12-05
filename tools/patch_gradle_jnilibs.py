"""lime'in app/build.gradle dosyasina jniLibs kaynagini ekler.

.libe ait .so dosyalari assets/ yerine lib/ altina girmeli; aksi halde
APK icinde .so bulunur ama Java tarafindan yuklenemez.
Idempotent: zaten varsa dokunmaz.
"""
import sys

block = """
	sourceSets {
		main {
			jniLibs.srcDirs = ['libs', 'lib']
		}
	}
"""


def main(path):
    with open(path, encoding='utf-8') as f:
        s = f.read()

    if 'jniLibs.srcDirs' in s:
        print('jniLibs zaten var, dokunulmadi')
        return

    if 'android {' not in s:
        print('android blogu yok, atlandi')
        return

    s = s.replace('android {', 'android {' + block, 1)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(s)
    print('jniLibs kaynagi eklendi')


if __name__ == '__main__':
    main(sys.argv[1])
