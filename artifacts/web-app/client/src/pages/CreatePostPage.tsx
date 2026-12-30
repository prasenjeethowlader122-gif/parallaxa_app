import React, { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { ArrowLeft, ImagePlus, X } from 'lucide-react';
import { apiFetch } from '../lib/api';
import { useAuth } from '../context/AuthContext';
import { UserAvatar } from '../components/UserAvatar';

export const CreatePostPage: React.FC = () => {
  const { user } = useAuth();
  const navigate = useNavigate();

  const [content, setContent] = useState('');
  const [mediaUrl, setMediaUrl] = useState('');
  const [uploading, setUploading] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleFileChange = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    if (!file.type.startsWith('image/')) {
      setError('Please select a valid image file.');
      return;
    }
    setError(null);
    setUploading(true);
    try {
      const form = new FormData();
      form.append('file', file);
      const res = await apiFetch<{ url: string }>('/upload', { method: 'POST', body: form });
      setMediaUrl(res.url);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to upload image. Please try again.');
    } finally {
      setUploading(false);
    }
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (uploading || submitting || (!content.trim() && !mediaUrl)) return;
    setError(null);
    setSubmitting(true);
    try {
      await apiFetch('/posts', {
        method: 'POST',
        body: JSON.stringify({ content: content.trim(), mediaUrls: mediaUrl ? [mediaUrl] : [] }),
      });
      navigate('/feed');
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to create post. Please try again.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="min-h-screen flex flex-col">
      <header className="sticky top-0 z-30 bg-white/95 dark:bg-[#0F172A]/95 backdrop-blur-md border-b border-[#E2E8F0] dark:border-[#334155] px-4 h-14 flex items-center justify-between">
        <div className="flex items-center gap-3">
          <button
            type="button"
            aria-label="Go back"
            onClick={() => navigate(-1)}
            className="p-1.5 rounded-full hover:bg-[#F8FAFC] dark:hover:bg-[#1E293B]"
          >
            <ArrowLeft className="w-5 h-5" />
          </button>
          <h1 className="font-bold text-[17px]">New Post</h1>
        </div>
        <button
          type="button"
          onClick={handleSubmit}
          disabled={submitting || uploading || (!content.trim() && !mediaUrl)}
          className="px-4 py-1.5 rounded-full bg-[#0095F6] text-white text-[14px] font-semibold disabled:opacity-50 cursor-pointer"
        >
          {submitting ? 'Posting...' : 'Post'}
        </button>
      </header>

      <div className="p-4 flex gap-3">
        <UserAvatar src={user?.avatarUrl} name={user?.displayName} size="md" />
        <div className="flex-1">
          {error && (
            <div
              role="alert"
              className="mb-3 rounded-xl border border-red-200 dark:border-red-900/60 bg-red-50 dark:bg-red-950/40 px-3 py-2 text-[14px] text-red-700 dark:text-red-300"
            >
              {error}
            </div>
          )}

          <textarea
            value={content}
            onChange={(e) => setContent(e.target.value)}
            placeholder="What's on your mind?"
            rows={5}
            className="w-full bg-transparent text-[16px] outline-none resize-none placeholder:text-[#94A3B8]"
          />

          {mediaUrl && (
            <div className="relative mt-3 rounded-2xl overflow-hidden border border-[#E2E8F0] dark:border-[#334155]">
              <img src={mediaUrl} alt="Preview" className="w-full max-h-80 object-cover" />
              <button
                type="button"
                aria-label="Remove image"
                onClick={() => setMediaUrl('')}
                className="absolute top-2 right-2 p-1.5 rounded-full bg-black/60 text-white"
              >
                <X className="w-4 h-4" />
              </button>
            </div>
          )}

          <div className="mt-4 pt-3 border-t border-[#E2E8F0] dark:border-[#334155] flex items-center justify-between">
            <label
              className={`inline-flex items-center gap-2 text-[#0095F6] text-[14px] font-medium ${
                uploading ? 'opacity-50 cursor-not-allowed' : 'cursor-pointer'
              }`}
            >
              <ImagePlus className="w-5 h-5" />
              <span>{uploading ? 'Uploading...' : 'Add Photo'}</span>
              <input
                type="file"
                accept="image/*"
                disabled={uploading}
                onChange={handleFileChange}
                className="hidden"
              />
            </label>
          </div>
        </div>
      </div>
    </div>
  );
};
