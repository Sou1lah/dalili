from fastapi.testclient import TestClient

from app.main import create_app
from app.settings import Settings


class FakeRepository:
    def __init__(self, matches=None, allowed=True):
        self.matches = matches or []
        self.allowed = allowed
        self.search_called = False

    def consume_quota(self, actor_id, minute_limit, daily_limit):
        return self.allowed

    def search(self, embedding, query, institution, limit):
        self.search_called = True
        return self.matches


class FakeProvider:
    def __init__(self):
        self.generated = False

    def embed_query(self, query):
        return [0.0] * 1536

    def stream_answer(self, question, language, evidence):
        self.generated = True
        yield "Réponse fondée"

    def close(self):
        pass


class EmptyProvider(FakeProvider):
    def stream_answer(self, question, language, evidence):
        self.generated = True
        yield ""


def _settings(**overrides):
    values = {
        "app_env": "development",
        "allow_unauthenticated_local": True,
    }
    values.update(overrides)
    return Settings(_env_file=None, **values)


def test_ask_streams_sources_and_answer():
    repository = FakeRepository(
        matches=[
            {
                "title": "Guide étudiant",
                "issuer": "UBMA",
                "source_url": "https://univ-annaba.dz/guide.pdf",
                "page_start": 3,
                "page_end": 3,
                "article_ref": None,
                "section_ref": "Inscription",
                "publication_date": None,
                "content": "Texte officiel.",
                "vector_similarity": 0.8,
            }
        ]
    )
    provider = FakeProvider()
    app = create_app(_settings(), repository=repository, provider=provider)

    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "Comment faire ?", "language": "fr"},
        )

    assert response.status_code == 200
    assert 'event: sources\ndata: {"found": true' in response.text
    assert '"title": "Guide étudiant"' in response.text
    assert 'event: token\ndata: {"text": "Réponse fondée"}' in response.text
    assert provider.generated


def test_weak_retrieval_abstains_without_generation():
    repository = FakeRepository(
        matches=[
            {
                "title": "Guide",
                "issuer": "UBMA",
                "source_url": "https://univ-annaba.dz/guide.pdf",
                "vector_similarity": 0.2,
            }
        ]
    )
    provider = FakeProvider()
    app = create_app(_settings(), repository=repository, provider=provider)

    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "A question", "language": "en"},
        )

    assert response.status_code == 200
    assert 'event: sources\ndata: {"found": false, "sources": []}' in response.text
    assert not provider.generated


def test_strong_lexical_match_is_kept_with_low_vector_similarity():
    repository = FakeRepository(
        matches=[
            {
                "title": "Règlement",
                "issuer": "UBMA",
                "source_url": "https://univ-annaba.dz/reglement.pdf",
                "vector_similarity": 0.2,
                "lexical_rank": 1,
                "content": "Article 12: inscription.",
            }
        ]
    )
    provider = FakeProvider()
    app = create_app(_settings(), repository=repository, provider=provider)

    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "article 12 inscription", "language": "fr"},
        )

    assert response.status_code == 200
    assert '"found": true' in response.text
    assert provider.generated


def test_empty_generation_returns_an_error_event():
    repository = FakeRepository(
        matches=[
            {
                "title": "Guide",
                "issuer": "UBMA",
                "source_url": "https://univ-annaba.dz/guide.pdf",
                "vector_similarity": 0.8,
                "content": "Texte officiel.",
            }
        ]
    )
    provider = EmptyProvider()
    app = create_app(_settings(), repository=repository, provider=provider)

    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "A question", "language": "en"},
        )

    assert response.status_code == 200
    assert 'event: error\ndata: {"code": "empty_generation"}' in response.text
    assert 'event: complete\ndata: {"found": true}' not in response.text


def test_production_endpoint_rejects_missing_authentication():
    repository = FakeRepository()
    provider = FakeProvider()
    app = create_app(
        _settings(
            app_env="production",
            allow_unauthenticated_local=False,
        ),
        repository=repository,
        provider=provider,
    )

    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "A question", "language": "en"},
        )

    assert response.status_code == 401
    assert not repository.search_called


class RefusingProvider(FakeProvider):
    def stream_answer(self, question, language, evidence):
        self.generated = True
        yield "NOT_"
        yield "FOUND"


def _match(**overrides):
    match = {
        "title": "Guide",
        "issuer": "UBMA",
        "source_url": "https://univ-annaba.dz/guide.pdf",
        "vector_similarity": 0.8,
        "content": "Texte officiel.",
    }
    match.update(overrides)
    return match


def test_model_refusal_becomes_not_found_template():
    app = create_app(
        _settings(),
        repository=FakeRepository(matches=[_match()]),
        provider=RefusingProvider(),
    )
    with TestClient(app) as client:
        response = client.post("/v1/ask", json={"question": "Météo ?", "language": "fr"})

    assert '"found": false, "sources": []' in response.text
    assert "Je n'ai pas trouvé" in response.text
    assert '"template": "not_found"' in response.text
    assert "NOT_FOUND" not in response.text


def test_no_evidence_uses_localized_not_found_template():
    app = create_app(_settings(), repository=FakeRepository(), provider=FakeProvider())
    with TestClient(app) as client:
        response = client.post("/v1/ask", json={"question": "سؤال", "language": "ar-DZ"})

    assert "لم أجد جوابًا" in response.text


def test_untrusted_source_is_labelled_and_warned():
    app = create_app(
        _settings(),
        repository=FakeRepository(
            matches=[_match(source_url="local:notice.pdf", trust_level="untrusted")]
        ),
        provider=FakeProvider(),
    )
    with TestClient(app) as client:
        response = client.post("/v1/ask", json={"question": "Comment ?", "language": "fr"})

    assert '"url": null, "trusted": false' in response.text
    assert "pas encore été vérifiées" in response.text
    assert '"template": "found"' in response.text


def test_personal_data_is_not_sent_to_the_model():
    from app.main import scrub_personal_data

    scrubbed = scrub_personal_data(
        "Mon matricule 202431012345, mail ali.b@univ-annaba.dz, tel +213 555 12 34 56, arrêté 711"
    )
    assert "202431012345" not in scrubbed
    assert "univ-annaba.dz" not in scrubbed
    assert "555" not in scrubbed
    assert "711" in scrubbed


def test_invalid_institution_is_rejected():
    app = create_app(_settings(), repository=FakeRepository(), provider=FakeProvider())
    with TestClient(app) as client:
        response = client.post(
            "/v1/ask",
            json={"question": "Comment ?", "language": "fr", "institution": "x'; drop"},
        )
    assert response.status_code == 422


class RecordingRepository(FakeRepository):
    def consume_quota(self, actor_id, minute_limit, daily_limit):
        self.actor_id = actor_id
        return True


def test_forwarded_client_ip_is_used_only_when_trusted():
    for trusted, expected in ((True, "local:203.0.113.7"), (False, "local:testclient")):
        repository = RecordingRepository()
        app = create_app(
            _settings(trust_proxy_headers=trusted), repository=repository, provider=FakeProvider()
        )
        with TestClient(app) as client:
            client.post(
                "/v1/ask",
                json={"question": "Comment ?", "language": "fr"},
                headers={"X-Forwarded-For": "203.0.113.7, 10.0.0.1"},
            )
        assert repository.actor_id == expected
