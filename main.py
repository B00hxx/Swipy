import firebase_admin
from firebase_admin import credentials, firestore
from newsapi import NewsApiClient
from openai import OpenAI
import hashlib
import os
import sys

# ================= CONFIGURATION =================
# Secrets come from environment variables; never commit real keys.
NEWS_API_KEY = os.getenv("NEWS_API_KEY")
OPENAI_API_KEY = os.getenv("OPENAI_API_KEY")
SERVICE_ACCOUNT_PATH = os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "service-account.json")

missing = [name for name, value in (("NEWS_API_KEY", NEWS_API_KEY), ("OPENAI_API_KEY", OPENAI_API_KEY)) if not value]
if missing:
    sys.exit(f"Missing environment variable(s): {', '.join(missing)}. See .env.example.")
if not os.path.exists(SERVICE_ACCOUNT_PATH):
    sys.exit(f"Firebase service account key not found at '{SERVICE_ACCOUNT_PATH}'.")

# Initialize 1: NewsAPI
newsapi = NewsApiClient(api_key=NEWS_API_KEY)

# Initialize 2: OpenAI
client = OpenAI(api_key=OPENAI_API_KEY)

# Initialize 3: Firebase Database
cred = credentials.Certificate(SERVICE_ACCOUNT_PATH)
firebase_admin.initialize_app(cred)
db = firestore.client()

def summarize_article(title, description):
    """
    Uses OpenAI to turn a news blurb into 3 bullet points.
    """
    prompt = f"""
    You are a news editor for a Gen-Z news app. 
    Summarize the following news article into exactly 3 short, punchy bullet points.
    Do not use introductory text. Just the bullets.
    
    Article Title: {title}
    Context: {description or "(no description provided)"}
    """
    
    try:
        response = client.chat.completions.create(
            model="gpt-4o-mini", # Cheap and fast model
            messages=[{"role": "user", "content": prompt}],
            max_tokens=150
        )
        return response.choices[0].message.content.strip()
    except Exception as e:
        print(f"Error summarizing: {e}")
        return description or "" # Fallback to original text if AI fails

def run_news_pipeline():
    print("🚀 Fetching top news...")
    
    # 1. Get raw news (e.g., Tech news from US)
    top_headlines = newsapi.get_top_headlines(
        category='technology',
        language='en',
        country='us',
        page_size=10 # Limit to 10 for testing
    )

    articles = top_headlines.get('articles', [])
    print(f"Found {len(articles)} articles. Processing...")

    for article in articles:
        # SKIP if the article has no image (Tinder UI needs images!)
        if not article.get('urlToImage') or not article.get('url') or not article.get('title'):
            print(f"Skipping {article.get('title')} (missing image, URL or title)")
            continue

        # 2. Create a unique ID for the article (using the URL)
        # This prevents adding the same article twice if you run the script again.
        article_id = hashlib.md5(article['url'].encode()).hexdigest()
        
        # Check if we already have this article in Firebase
        doc_ref = db.collection('news_segments').document(article_id)
        if doc_ref.get().exists:
            print(f"Skipping {article['title']} (Already in DB)")
            continue

        print(f"🧠 AI Summarizing: {article['title']}...")
        
        # 3. Generate AI Summary
        ai_summary = summarize_article(article['title'], article.get('description'))

        # 4. Prepare data for Firebase
        news_data = {
            "title": article['title'],
            "summary": ai_summary,
            "imageUrl": article['urlToImage'],
            "articleUrl": article['url'],
            "source": (article.get('source') or {}).get('name') or "News",
            "publishedAt": article.get('publishedAt'),
            "likes": 0 # We will increment this later in the app
        }

        # 5. Upload to Firebase
        doc_ref.set(news_data)
        print("✅ Saved to Firebase!")

if __name__ == "__main__":
    run_news_pipeline()
