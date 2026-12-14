.PHONY: up down ps logs train test lint build-inference health ready metrics predict

up:
	docker compose up -d --build

down:
	docker compose down

ps:
	docker compose ps

logs:
	docker compose logs --tail=100

train:
	python ./app/scripts/train.py

test:
	pytest app/tests backend/tests/inference

lint:
	ruff check app backend

build-inference:
	docker compose build inference

health:
	powershell -Command "Invoke-WebRequest -Uri http://localhost:8001/health -UseBasicParsing"

ready:
	powershell -Command "Invoke-WebRequest -Uri http://localhost:8001/ready -UseBasicParsing"

metrics:
	powershell -Command "Invoke-WebRequest -Uri http://localhost:8001/metrics -UseBasicParsing"

predict:
	powershell -Command "Invoke-RestMethod -Uri http://localhost:8001/predict -Method Post -ContentType 'application/json' -Body '{\"features\":[1,2,3,4,5,6,7,8,9,10]}'"
