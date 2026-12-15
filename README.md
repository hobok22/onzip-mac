# OnZip for Mac · 온집

맥에서 작업한 파일과 폴더를 윈도우에 전달할 때 쓰는 로컬 ZIP 변환기입니다.

[홈페이지](https://hobok22.github.io/onzip-mac/) · [1.2.1 베타 다운로드](https://github.com/hobok22/onzip-mac/releases/download/v1.2.1-beta.1/OnZip.dmg)

## 설치와 사용

macOS 14 이상용 Universal 앱입니다. DMG를 열고 OnZip을 응용 프로그램으로 옮깁니다. Apple 공증과 Developer ID 서명이 없어 macOS가 실행을 차단할 수 있습니다. Apple Silicon에서 변환 엔진을 테스트했습니다. Intel과 Windows 실기기 검증은 아직입니다.

1. 앱 창이나 아이콘에 파일을 놓습니다. Finder의 서비스 메뉴에서도 실행할 수 있습니다.
2. 저장 위치를 고릅니다. 일반 파일은 하나로 묶고 ZIP은 각각 변환합니다.
3. Finder에서 결과물 이름이 시안_WIN.zip처럼 표시되는지 확인합니다.

원본은 기본으로 유지합니다. 휴지통 옵션을 켜면 앱을 재실행해도 해제할 때까지 유지됩니다. 전체 작업 성공 후 입력 ZIP만 추가 확인 없이 옮깁니다. 중요한 자료는 별도 백업하세요. 앱은 파일을 업로드하지 않습니다.

## 처리 범위

- UTF-8 및 NFC, Windows 속성, DEFLATE, CRC 및 SHA-256 검사
- __MACOSX, .DS_Store, AppleDouble 제외
- 암호 ZIP, 심볼릭 링크, 경로 충돌 및 금지 이름 거부
- UTF-8이 아닌 기존 코드페이지나 긴 Windows 경로는 호환을 보장하지 않습니다. 신뢰할 수 있는 파일로만 사용하세요. 임시 저장 공간과 하드 링크를 지원하는 출력 위치가 필요합니다.

## 빌드

macOS에서 Xcode Command Line Tools와 python.org의 CPython 3.13.12 universal2를 준비합니다. bash build.sh 를 실행하면 임시 build 폴더에 앱과 DMG가 생성됩니다. 첫 번째 인자로 Python.framework/Versions/3.13 경로를 지정할 수 있습니다. python3 test.py convert.py 로 엔진을 별도 검사할 수 있습니다.

## 라이선스

앱 소스는 MIT입니다. 배포판은 CPython의 일부 표준 라이브러리와 런타임을 재배치하고 자체 실행기를 사용합니다. Python의 별도 라이선스는 앱 내부 Contents/Resources/runtime/lib/python3.13/LICENSE.txt 에 포함됩니다.
