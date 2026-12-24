.PHONY: app run test clean

# .app 만들기
app:
	./scripts/build-app.sh

# 만들고 바로 실행 (메뉴바에 에어팟 아이콘이 뜸)
run: app
	open ~/Applications/AirMouse.app

# 순수 로직 테스트 (맥·리눅스 둘 다)
test:
	swift test

clean:
	rm -rf .build build
